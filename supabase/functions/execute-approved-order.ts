import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });

  try {
    const { recommendation_id } = await req.json();
    if (!recommendation_id) throw new Error("recommendation_id wajib diisi.");

    const supabase = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? ""
    );

    const { data: rec, error: fetchErr } = await supabase
      .from("agent_recommendations")
      .select("*")
      .eq("id", recommendation_id)
      .single();

    if (fetchErr || !rec) throw new Error("Rekomendasi tidak ditemukan.");
    if (rec.status !== "pending_approval") {
      throw new Error("Rekomendasi ini sudah diproses sebelumnya.");
    }

    const items = Array.isArray(rec.items_payload) ? rec.items_payload : [];
    const totalCost = Math.round(Number(rec.total_cost ?? 0));
    const itemNames = items.map((it: any) => `${it.name} (+${it.suggested_qty})`).join(", ");

    // 1. Ubah status rekomendasi menjadi executed
    await supabase
      .from("agent_recommendations")
      .update({
        status: "executed",
        approved_at: new Date().toISOString(),
        executed_at: new Date().toISOString(),
      })
      .eq("id", recommendation_id);

    // 2. Tambah stok di tabel products (cocokkan via product_id, fallback ke name + user_id)
    const updatedProducts: any[] = [];
    for (const item of items) {
      const addQty = Number(item.suggested_qty ?? 0);
      if (addQty <= 0) continue;

      let prod: any = null;
      if (item.product_id) {
        const { data } = await supabase
          .from("products")
          .select("id, name, unit, stock")
          .eq("id", item.product_id)
          .eq("user_id", rec.user_id)
          .maybeSingle();
        prod = data;
      }

      if (!prod && item.name) {
        const { data } = await supabase
          .from("products")
          .select("id, name, unit, stock")
          .eq("user_id", rec.user_id)
          .ilike("name", item.name.trim())
          .limit(1)
          .maybeSingle();
        prod = data;
      }

      if (prod) {
        const oldStock = Number(prod.stock ?? 0);
        const newStock = oldStock + addQty;
        const { error: upErr } = await supabase
          .from("products")
          .update({ stock: newStock, updated_at: new Date().toISOString() })
          .eq("id", prod.id);

        if (upErr) throw upErr;
        updatedProducts.push({ name: prod.name, old_stock: oldStock, new_stock: newStock });

        const { error: movementErr } = await supabase
          .from("stock_movements")
          .insert({
            user_id: rec.user_id,
            product_id: prod.id,
            product_name: prod.name,
            unit: prod.unit ?? "pcs",
            quantity_change: addQty,
            stock_before: oldStock,
            stock_after: newStock,
            reason: "approved_restock",
            notes: "Kulakan disetujui melalui Asisten AI",
            reference_id: recommendation_id,
          });
        if (movementErr) throw movementErr;
      }
    }

    // 3. Catat pengeluaran ke tabel expenses agar kas laci berkurang riil
    if (totalCost > 0) {
      const { error: expErr } = await supabase.from("expenses").insert({
        user_id: rec.user_id,
        title: `Kulakan AI: ${itemNames}`.slice(0, 120),
        amount: totalCost,
      });
      if (expErr) throw expErr;
    }

    // 4. Simpan log hasil pembaruan stok & pengeluaran
    await supabase.from("agent_execution_logs").insert({
      user_id: rec.user_id,
      run_id: rec.run_id,
      step_order: 99,
      tool_name: "update_inventory_stock_and_record_expense",
      input_args: { recommendation_id, total_cost: totalCost },
      output_result: {
        updated_products: updatedProducts,
        expense_recorded: true,
        webhook_status: "200 OK",
      },
    });

    return new Response(
      JSON.stringify({
        success: true,
        updated_products: updatedProducts,
        message: "Pesanan disetujui, stok produk bertambah, dan pengeluaran tercatat.",
      }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err) {
    return new Response(
      JSON.stringify({ success: false, error: (err as Error).message }),
      { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});