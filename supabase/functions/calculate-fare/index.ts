import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const auth = req.headers.get("Authorization");
    if (!auth) return new Response(JSON.stringify({error:"Unauthorized"}), {status:401,headers:{...cors,"Content-Type":"application/json"}});
    const client = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: auth } }
    });
    const { data: userData, error: userError } = await client.auth.getUser();
    if (userError || !userData.user) throw new Error("Unauthorized");

    const body = await req.json();
    const category = String(body.vehicle_category ?? "");
    const country = String(body.country_code ?? "");
    const state = body.state_code ? String(body.state_code) : null;
    const city = body.city_code ? String(body.city_code) : null;
    const km = Number(body.distance_km);
    const waiting = Number(body.waiting_minutes ?? 0);
    if (!category || !country || !Number.isFinite(km) || km < 0 || km > 2000 || !Number.isFinite(waiting) || waiting < 0 || waiting > 1440) {
      throw new Error("Invalid calculation input");
    }

    const today = new Date().toISOString().slice(0,10);
    let q = client.from("fare_rules").select("*")
      .eq("country_code", country).eq("vehicle_category", category)
      .eq("approved", true).lte("effective_from", today)
      .or(`effective_to.is.null,effective_to.gte.${today}`)
      .order("effective_from", {ascending:false}).limit(20);
    if (state) q = q.eq("state_code", state);
    if (city) q = q.eq("city_code", city);
    const { data: rules, error } = await q;
    if (error) throw error;
    if (!rules || rules.length === 0) {
      return new Response(JSON.stringify({
        currency: null, total: null, rule_status: "no_verified_rule",
        message: "No approved, date-valid official fare rule is available for this location and vehicle. Do not treat a market estimate as a legal fare."
      }), {headers:{...cors,"Content-Type":"application/json"}});
    }
    // Prefer most specific city rule, then state, then country.
    const rule = [...rules].sort((a,b) =>
      (Number(!!b.city_code)*2 + Number(!!b.state_code)) -
      (Number(!!a.city_code)*2 + Number(!!a.state_code)
    )[0];

    const distanceCharge = Math.max(0, km - Number(rule.included_km)) * Number(rule.per_km);
    const waitingCharge = waiting * Number(rule.waiting_per_min);
    const subtotal = Number(rule.base_fare) + distanceCharge + waitingCharge + Number(rule.fixed_fee);
    const surcharge = subtotal * Number(rule.night_surcharge_pct) / 100;
    const total = Math.round((subtotal + surcharge) * 100) / 100;

    return new Response(JSON.stringify({
      currency: rule.currency, total, rule_status: "approved_official_rule",
      rule_id: rule.id, source_url: rule.source_url, source_title: rule.source_title,
      notification_reference: rule.notification_reference,
      effective_from: rule.effective_from, effective_to: rule.effective_to,
      breakdown: {
        base_fare: Number(rule.base_fare),
        distance_km: km,
        included_km: Number(rule.included_km),
        distance_charge: Math.round(distanceCharge*100)/100,
        waiting_charge: Math.round(waitingCharge*100)/100,
        fixed_fee: Number(rule.fixed_fee),
        night_surcharge: Math.round(surcharge*100)/100
      },
      disclaimer: "Estimate based on the selected approved rule; actual meter, tolls, route and local conditions may differ."
    }), {headers:{...cors,"Content-Type":"application/json"}});
  } catch (e) {
    return new Response(JSON.stringify({error:String(e)}), {status:400,headers:{...cors,"Content-Type":"application/json"}});
  }
});
