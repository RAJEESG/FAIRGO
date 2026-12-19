
import { Webhook } from "https://esm.sh/standardwebhooks@1.0.0";

const META_API_VERSION = "v27.0";

const jsonResponse = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  try {
    // Read the original signed request body
    const payload = await req.text();

    const hookSecret = Deno.env.get("SEND_SMS_HOOK_SECRET");
    const waToken = Deno.env.get("META_WA_TOKEN");
    const phoneNumberId = Deno.env.get("META_PHONE_NUMBER_ID");
    const templateName = Deno.env.get("META_OTP_TEMPLATE_NWME");

    if (!hookSecret || !waToken || !phoneNumberId || !templateName) {
      throw new Error("Required Edge Function secrets are missing");
    }

    // Verify Supabase Auth Hook signature
    const secret = hookSecret.replace(/^v1,whsec_/, "");
    const webhook = new Webhook(secret);

    const headers = Object.fromEntries(req.headers.entries());
    const event = webhook.verify(payload, headers) as {
      user?: { phone?: string };
      sms?: { otp?: string };
    };

    const phone = event.user?.phone;
    const otp = event.sms?.otp;

    if (!phone || !otp) {
      throw new Error("Phone number or OTP missing in hook payload");
    }

    // WhatsApp recipient number: digits only, international format
    const recipient = phone.replace(/\D/g, "");

    // Meta WhatsApp Authentication Template
    const messagePayload = {
      messaging_product: "whatsapp",
      recipient_type: "individual",
      to: recipient,
      type: "template",
      template: {
        name: templateName,
        language: { code: "en_US" },
        components: [
          {
            type: "body",
            parameters: [
              { type: "text", text: otp },
            ],
          },
          {
            type: "button",
            sub_type: "url",
            index: "0",
            parameters: [
              { type: "text", text: otp },
            ],
          },
        ],
      },
    };

    const metaResponse = await fetch(
      `https://graph.facebook.com/${META_API_VERSION}/${phoneNumberId}/messages`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${waToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify(messagePayload),
      }
    );

    const metaResult = await metaResponse.json();

    if (!metaResponse.ok) {
      console.error("Meta WhatsApp API error:", JSON.stringify(metaResult));

      // Auth Hook expects a JSON response.
      return jsonResponse({
        error: {
          http_code: 400,
          message: "WhatsApp message delivery failed",
        },
      });
    }

    console.log("WhatsApp OTP message accepted by Meta.");

    // Successful Send SMS Hook response
    return jsonResponse({});
  } catch (error) {
    console.error("Send SMS Hook error:", error);

    return jsonResponse({
      error: {
        http_code: 500,
        message: "Unable to process WhatsApp OTP request",
      },
    });
  }
});
