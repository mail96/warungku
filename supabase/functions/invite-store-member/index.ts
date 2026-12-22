import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authorization = req.headers.get("Authorization");
    const accessToken = authorization?.replace(/^Bearer\s+/i, "").trim();
    if (!accessToken) throw new Error("Sesi login tidak ditemukan.");

    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    if (!supabaseUrl || !anonKey || !serviceRoleKey) {
      throw new Error("Konfigurasi Supabase belum lengkap.");
    }

    const authClient = createClient(supabaseUrl, anonKey);
    const { data: authData, error: authError } =
      await authClient.auth.getUser(accessToken);
    if (authError || !authData.user) {
      throw new Error("Sesi login tidak valid atau sudah berakhir.");
    }

    const body = await req.json();
    const ownerId = String(body?.owner_id ?? "");
    const email = String(body?.email ?? "").trim().toLowerCase();

    if (ownerId !== authData.user.id) {
      throw new Error("Hanya pemilik warung yang dapat mengundang kasir.");
    }
    if (!email || !email.includes("@")) {
      throw new Error("Email kasir tidak valid.");
    }

    const adminClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false },
    });

    const { data: inviteData, error: inviteError } =
      await adminClient.auth.admin.inviteUserByEmail(email);
    if (inviteError || !inviteData.user) {
      throw new Error(inviteError?.message ?? "Undangan kasir gagal dibuat.");
    }

    const { error: memberError } = await adminClient
      .from("store_members")
      .insert({
        owner_id: ownerId,
        user_id: inviteData.user.id,
        email,
        role: "cashier",
        is_active: true,
      });

    if (memberError) {
      throw new Error(
        `Undangan dibuat tetapi anggota belum tersimpan: ${memberError.message}`,
      );
    }

    return new Response(
      JSON.stringify({ success: true, user_id: inviteData.user.id }),
      {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  } catch (error) {
    return new Response(
      JSON.stringify({
        success: false,
        error: error instanceof Error ? error.message : "Undangan gagal.",
      }),
      {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  }
});
