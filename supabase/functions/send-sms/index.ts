
import { Webhook } from "https://esm.sh/standardwebhooks@1.0.0";

const hookSecret = Deno.env.get("SEND_SMS_HOOK_SECRET")?.replace(
  "v1,whsec_",
  "",
);

const metaToken = Deno.env.get("META_WA_TOKEN");
const phoneNumberId = Deno.env.get("META_PHONE_NUMBER_ID");
const templateName = Deno.env.get("META_OTP_TEMPLATE_NWME");
const graphVersion = "v27.0";

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return new Response("Method not allowed", { status: 405 });
  }

  if (!hookSecret || !metaToken || !phoneNumberId || !templateName) {
    console.error("Required Edge Function secrets are missing");
    return new Response("Server configuration error", { status: 500 });
  }

  try {
    const payload = await req.text();
    const headers = Object.fromEntries(req.headers);
    const webhook = new Webhook(hookSecret);

    const event = webhook.verify(payload, headers) as {
      user?: { phone?: string };
      sms?: { otp?: string };
    };

    const phone = event.user?.phone;
    const otp = event.sms?.otp;

    if (!phone || !otp) {
      return new Response("Phone or OTP missing", { status: 400 });
    }

    // Expect international format, e.g. +919876543210
    if (!/^\+[1-9]\d{7,14}$/.test(phone)) {
      return new Response("Invalid phone number format", { status: 400 });
    }

    if (!/^\d{6}$/.test(otp)) {
      return new Response("Invalid OTP format", { status: 400 });
    }

    const response = await fetch(
      `https://graph.facebook.com/${graphVersion}/${phoneNumberId}/messages`,
      {
        method: "POST",
        headers: {
          "Authorization": `Bearer ${metaToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          messaging_product: "whatsapp",
          recipient_type: "individual",
          to: phone.replace("+", ""),
          type: "template",
          template: {
            name: templateName,
            language: { code: "en_US" },
            components: [
              {
                type: "body",
                parameters: [{ type: "text", text: otp }],
              },
              {
                type: "button",
                sub_type: "url",
                index: "0",
                parameters: [{ type: "text", text: otp }],
              },
            ],
          },
        }),
      },
    );

    if (!response.ok) {
      const errorBody = await response.text();
      console.error("WhatsApp API error:", response.status, errorBody);
      return new Response("WhatsApp message delivery failed", {
        status: 502,
      });
    }

    return new Response(JSON.stringify({}), {
  status: 200,
  headers: { "Content-Type": "application/json" },
});
  } catch (error) {
    console.error("Send SMS hook error:", error);
    return new Response("Invalid hook request or delivery error", {
      status: 400,
    });
  }
});
