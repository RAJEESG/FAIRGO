import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function haversineKm(a: any, b: any) {
  const rad = (v: number) => v * Math.PI / 180;
  const dLat = rad(Number(b.latitude) - Number(a.latitude));
  const dLon = rad(Number(b.longitude) - Number(a.longitude));
  const lat1 = rad(Number(a.latitude)), lat2 = rad(Number(b.latitude));
  const h = Math.sin(dLat/2)**2 + Math.cos(lat1)*Math.cos(lat2)*Math.sin(dLon/2)**2;
  return 6371 * 2 * Math.atan2(Math.sqrt(h), Math.sqrt(1-h));
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", {headers:cors});
  try {
    const auth = req.headers.get("Authorization");
    if (!auth) throw new Error("Unauthorized");
    const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: {headers:{Authorization:auth}}
    });
    const {data: ud, error: ue} = await supabase.auth.getUser();
    if (ue || !ud.user) throw new Error("Unauthorized");
    const {trip_id} = await req.json();
    if (!trip_id) throw new Error("trip_id is required");

    const {data: trip, error: te} = await supabase.from("trip_sessions")
      .select("*").eq("id", trip_id).eq("user_id", ud.user.id).single();
    if (te || !trip) throw new Error("Trip not found");
    if (trip.status !== "completed") throw new Error("Trip must be completed before fare calculation");

    const {data: points, error: pe} = await supabase.from("trip_gps_points")
      .select("recorded_at,latitude,longitude,accuracy_m,accepted")
      .eq("trip_id", trip_id).eq("user_id", ud.user.id).eq("accepted", true)
      .order("recorded_at", {ascending:true});
    if (pe) throw pe;
    if (!points || points.length < 2) throw new Error("Not enough accepted GPS points");

    let km = 0, stationarySeconds = 0;
    for (let i=1;i<points.length;i++) {
      const a = points[i-1], b = points[i];
      const elapsed = (new Date(b.recorded_at).getTime()-new Date(a.recorded_at).getTime())/1000;
      if (elapsed <= 0 || elapsed > 180) continue; // avoid inventing distance/time across large gaps
      const segment = haversineKm(a,b);
      if (segment < 0.008) stationarySeconds += elapsed;
      else km += segment;
    }
    km = Math.round(km*1000)/1000;
    const waitingMinutes = Math.round(stationarySeconds/60*100)/100;

    const today = new Date().toISOString().slice(0,10);
    let q = supabase.from("fare_rules").select("*")
      .eq("country_code", trip.country_code)
      .eq("vehicle_category", trip.vehicle_category)
      .eq("approved", true)
      .eq("legal_status", "verified_current")
      .lte("effective_from", today)
      .or(`effective_to.is.null,effective_to.gte.${today}`)
      .order("effective_from",{ascending:false}).limit(20);
    if (trip.state_code) q=q.eq("state_code",trip.state_code);
    if (trip.city_code) q=q.eq("city_code",trip.city_code);
    const {data: rules,error: re}=await q;
    if (re) throw re;
    if (!rules?.length) {
      return new Response(JSON.stringify({
        trip_id, distance_km:km, waiting_minutes:waitingMinutes,
        fare_status:"no_verified_current_rule",
        message:"No approved current government fare rule is available. Do not show a statutory fare."
      }),{headers:{...cors,"Content-Type":"application/json"}});
    }
    const rule=[...rules].sort((a,b)=>
      (Number(!!b.city_code)*2+Number(!!b.state_code))-
      (Number(!!a.city_code)*2+Number(!!a.state_code)
    )[0];

    let amount:number|null=null, breakdown:any={}, status="calculated";
    const base=Number(rule.base_fare||0), fixed=Number(rule.fixed_fee||0);
    if (rule.formula_type==="per_km") {
      amount=base+Math.max(0,km-Number(rule.included_km||0))*Number(rule.per_km||0)+fixed;
    } else if (rule.formula_type==="per_km_minimum") {
      const byDistance=km*Number(rule.per_km||0);
      amount=Math.max(Number(rule.minimum_fare||0),byDistance)+fixed;
    } else if (rule.formula_type==="distance_step") {
      const extra=Math.max(0,km-Number(rule.included_km||0))*1000;
      const step=Number(rule.distance_step_m||0);
      if (!step || !Number(rule.charge_per_step)) {
        status="manual_review_required";
      } else {
        const units=Math.ceil(extra/step);
        amount=base+units*Number(rule.charge_per_step)+fixed;
      }
    } else {
      status="manual_review_required";
    }

    if (amount!==null) {
      // Night-time and special return-journey conditions require an explicit tested rule
      // implementation. Do not silently apply a generic percentage here.
      breakdown={base_or_minimum:base, distance_km:km, waiting_minutes:waitingMinutes, fixed_fee:fixed};
      amount=Math.round(amount*100)/100;
    }
    const result={
      trip_id,distance_km:km,waiting_minutes:waitingMinutes,
      fare_status:status,
      currency:rule.currency,
      estimated_total:amount,
      breakdown,
      rule_id:rule.id,
      source_url:rule.source_url,
      notification_reference:rule.notification_reference,
      effective_from:rule.effective_from,
      disclaimer:"GPS trace estimate only. It is not a certified meter reading or a guarantee of the final legal payable fare."
    };
    await supabase.from("trip_sessions").update({
      gps_distance_km:km,waiting_minutes:waitingMinutes,fare_result:result
    }).eq("id",trip_id).eq("user_id",ud.user.id);
    return new Response(JSON.stringify(result),{headers:{...cors,"Content-Type":"application/json"}});
  } catch(e) {
    return new Response(JSON.stringify({error:String(e)}),{status:400,headers:{...cors,"Content-Type":"application/json"}});
  }
});
