
import { Webhook } from "https://esm.sh/standardwebhooks@1.0.0";

// Supabase Send SMS Hook secret
const rawHookSecret = Deno.env.get("SEND_SMS_HOOK_SECRET")?.trim();
const hookSecret = rawHookSecret?.replace(/^v1,whsec_/, "");

// Meta WhatsApp credentials
const metaToken = Deno.env.get("META_WA_TOKEN");
const phoneNumberId = Deno.env.get("META_PHONE_NUMBER_ID");

// Keep this exact secret name
const templateName = Deno.env.get("META_OTP_TEMPLATE_NWME");

const graphVersion = "v27.0";

function jsonResponse(
  data: Record<string, unknown>,
  status = 200,
) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  // Check required secrets
  if (!hookSecret || !metaToken || !phoneNumberId || !templateName) {
    console.error("Missing required Edge Function secrets:", {
      SEND_SMS_HOOK_SECRET: !!hookSecret,
      META_WA_TOKEN: !!metaToken,
      META_PHONE_NUMBER_ID: !!phoneNumberId,
      META_OTP_TEMPLATE_NWME: !!templateName,
    });

    return jsonResponse({ error: "Server configuration error" }, 500);
  }

  // Read the original request body for signature verification
  const payload = await req.text();

  let event: {
    user?: {
      phone?: string;
    };
    sms?: {
      otp?: string;
    };
  };

  // Verify Supabase webhook signature
  try {
    const webhook = new Webhook(hookSecret);
    const headers = Object.fromEntries(req.headers.entries());

    event = webhook.verify(payload, headers) as typeof event;
  } catch (error) {
    console.error(
      "Webhook signature verification failed:",
      error instanceof Error ? error.message : String(error),
    );

    return jsonResponse(
      { error: "Invalid Supabase webhook signature" },
      401,
    );
  }

  // Read phone number and OTP from Supabase payload
  const phone = event.user?.phone;
  const otp = event.sms?.otp;

  if (!phone || !otp) {
    console.error("Webhook payload missing phone or OTP", {
      hasPhone: !!phone,
      hasOtp: !!otp,
    });

    return jsonResponse(
      { error: "Phone number or OTP missing in hook payload" },
      400,
    );
  }

  // Validate international phone format
  if (!/^\+[1-9]\d{7,14}$/.test(phone)) {
    console.error("Invalid phone number format");
    return jsonResponse(
      { error: "Invalid international phone number format" },
      400,
    );
  }

  // Supabase phone OTP is expected to be 6 digits
  if (!/^\d{6}$/.test(otp)) {
    console.error("Invalid OTP format received from Supabase");
    return jsonResponse(
      { error: "Invalid OTP format" },
      400,
    );
  }

  // Prepare WhatsApp authentication template
  const whatsappPayload = {
    messaging_product: "whatsapp",
    recipient_type: "individual",
    to: phone.replace("+", ""),
    type: "template",
    template: {
      name: templateName,
      language: {
        code: "en_US",
      },
      components: [
        {
          type: "body",
          parameters: [
            {
              type: "text",
              text: otp,
            },
          ],
        },
        {
          type: "button",
          sub_type: "url",
          index: "0",
          parameters: [
            {
              type: "text",
              text: otp,
            },
          ],
        },
      ],
    },
  };

  // Send OTP through Meta WhatsApp Cloud API
  try {
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 4000);

    let response: Response;

    try {
      response = await fetch(
        `https://graph.facebook.com/${graphVersion}/${phoneNumberId}/messages`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${metaToken}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify(whatsappPayload),
          signal: controller.signal,
        },
      );
    } finally {
      clearTimeout(timeout);
    }

    const responseText = await response.text();

    if (!response.ok) {
      // Do not log the OTP or access token
      console.error("Meta WhatsApp API rejected the message:", {
        status: response.status,
        response: responseText,
      });

      return jsonResponse(
        { error: "WhatsApp delivery failed" },
        502,
      );
    }

    console.log("WhatsApp OTP message accepted by Meta", {
      status: response.status,
      phoneSuffix: phone.slice(-4),
    });

    // Supabase expects a successful HTTP response from the hook
    return jsonResponse({});
  } catch (error) {
    console.error(
      "WhatsApp request failed:",
      error instanceof Error ? error.message : String(error),
    );

    return jsonResponse(
      { error: "WhatsApp request failed or timed out" },
      502,
    );
  }
});
