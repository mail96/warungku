import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const agentTools = [
  {
    functionDeclarations: [
      {
        name: "get_inventory_overview",
        description:
          "Mengambil daftar produk aktif milik warung beserta stok saat ini, batas stok minimum (min_stock), harga modal (buy_price), harga jual (sell_price), dan satuan grosir. Bisa difilter berdasarkan kata kunci nama produk jika pengguna menanyakan barang tertentu.",
        parameters: {
          type: "OBJECT",
          properties: {
            keyword: {
              type: "STRING",
              description: "Opsional: kata kunci nama barang (misal 'minyak', 'beras', 'air'). Kosongkan jika ingin melihat seluruh inventori.",
            },
          },
        },
      },
      {
        name: "check_available_cash",
        description:
          "Menghitung Uang Kas Fisik di Laci hari ini (penjualan tunai + pelunasan bon - biaya operasional) dan batas anggaran aman kulakan (65% dari kas).",
        parameters: { type: "OBJECT", properties: {} },
      },
      {
        name: "match_suppliers",
        description: "Mengambil daftar pemasok (supplier) aktif yang tersedia beserta estimasi waktu kirim.",
        parameters: { type: "OBJECT", properties: {} },
      },
      {
        name: "check_market_price_trends",
        description:
          "Mencari informasi terbaru tren harga bahan pokok/sembako di pasar Indonesia hari ini (mana yang sedang naik atau turun seperti beras, minyak goreng, gula pasir, telur ayam, tepung, cabai) menggunakan pencarian web real-time.",
        parameters: {
          type: "OBJECT",
          properties: {
            commodity_focus: {
              type: "STRING",
              description: "Opsional: komoditas sembako yang ingin dicek harganya (default: 'sembako beras minyak goreng gula telur').",
            },
          },
        },
      },
      {
        name: "save_restock_draft",
        description:
          "Menyimpan draf pesanan kulakan ke database agar menunggu persetujuan pemilik warung (Human-in-the-Loop). Hanya panggil tool ini jika memang ada barang yang perlu dikulak dan kas laci mencukupi.",
        parameters: {
          type: "OBJECT",
          properties: {
            reasoning_summary: {
              type: "STRING",
              description:
                "Penjelasan ringkas dan jelas dalam Bahasa Indonesia mengenai produk kritis, kecukupan kas laci, dan alasan jumlah kulakan.",
            },
            cash_snapshot: { type: "NUMBER", description: "Saldo uang kas fisik di laci saat ini." },
            total_cost: {
              type: "NUMBER",
              description: "Total biaya kulakan (wajib <= safe_budget_limit jika kas positif).",
            },
            items_payload: {
              type: "ARRAY",
              description: "Daftar item yang direkomendasikan untuk dikulak.",
              items: {
                type: "OBJECT",
                properties: {
                  product_id: { type: "STRING" },
                  name: { type: "STRING" },
                  current_stock: { type: "NUMBER" },
                  suggested_qty: { type: "NUMBER" },
                  unit_price: { type: "NUMBER" },
                  supplier_name: { type: "STRING" },
                },
              },
            },
          },
          required: ["reasoning_summary", "cash_snapshot", "total_cost", "items_payload"],
        },
      },
    ],
  },
];

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });

  try {
    const body = await req.json();
    const user_prompt = (body?.user_prompt ?? "").toString().trim();

    const authorization = req.headers.get("Authorization");
    const accessToken = authorization?.replace(/^Bearer\s+/i, "").trim();
    if (!accessToken) throw new Error("Sesi login tidak ditemukan.");

    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    if (!supabaseUrl || !supabaseAnonKey) {
      throw new Error("Konfigurasi Supabase untuk validasi login belum tersedia.");
    }

    const authClient = createClient(supabaseUrl, supabaseAnonKey);
    const { data: authData, error: authError } =
      await authClient.auth.getUser(accessToken);
    if (authError || !authData.user) {
      throw new Error("Sesi login tidak valid atau sudah berakhir.");
    }
    const user_id = authData.user.id;

    if (body?.user_id && body.user_id !== user_id) {
      throw new Error("Akun pada permintaan tidak sesuai dengan sesi login.");
    }

    const geminiApiKey = (Deno.env.get("GEMINI_API_KEY") ?? "").trim();
    if (!geminiApiKey) {
      throw new Error("Secret GEMINI_API_KEY kosong atau belum terbaca di Supabase.");
    }

    const supabase = createClient(
      supabaseUrl,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? ""
    );

    const runId = crypto.randomUUID();
    let stepOrder = 1;

    const logToolStep = async (toolName: string, inputArgs: unknown, outputResult: unknown) => {
      await supabase.from("agent_execution_logs").insert({
        user_id,
        run_id: runId,
        step_order: stepOrder++,
        tool_name: toolName,
        input_args: inputArgs,
        output_result: outputResult,
      });
    };

    const effectiveTask = user_prompt
      ? `Permintaan/Pertanyaan Pemilik Warung: "${user_prompt}"`
      : `Lakukan pemeriksaan rutin otomatis: cek stok kritis (stock <= min_stock), cek uang kas fisik di laci hari ini, cocokkan pemasok aktif, dan buat draf kulakan (save_restock_draft) jika ada stok kritis dan kas mencukupi.`;

    const contents: any[] = [
      {
        role: "user",
        parts: [
          {
            text: `Kamu adalah Asisten Kulakan, Inventori & Intelijen Pasar Otonom untuk pemilik warung sembako di Indonesia.
Aturan kerja wajib:
1. DILARANG mengarang atau menyebutkan nama produk dan harga warung sebelum memanggil tool get_inventory_overview.
2. Jika pemilik bertanya tentang stok, harga modal/jual, atau harga sembako hari ini, wajib panggil get_inventory_overview terlebih dahulu untuk melihat daftar barang asli di warung.
3. Jika pemilik bertanya tentang harga sembako yang sedang naik atau turun di pasar terbaru, panggil check_market_price_trends DAN get_inventory_overview agar kamu bisa membandingkan kondisi pasar dengan harga modal/jual asli di warung.
4. Jika pemilik meminta draf kulakan atau melakukan pemeriksaan rutin stok kritis, panggil get_inventory_overview, check_available_cash, dan match_suppliers. Jika ada barang kritis (stock <= min_stock) dan kas laci mencukupi, wajib panggil save_restock_draft.
5. Jawab dalam Bahasa Indonesia yang ringkas, langsung ke angka nyata warung, dan tanpa kalimat teknis error.
6. Jika check_market_price_trends melaporkan pencarian web tidak tersedia, jelaskan bahwa tren/harga pasar terkini tidak dapat diverifikasi. Jangan menebak atau menyajikan data lama sebagai data terbaru.
7. Kamu tidak dapat menghubungi atau mengirim pesan WhatsApp kepada pemasok. Kamu hanya dapat membaca kontak pemasok dan membuat draf kulakan. Jangan pernah mengklaim bahwa pemasok sudah dihubungi atau pesanan sudah dikirim.

${effectiveTask}`,
          },
        ],
      },
    ];
    let draftSaved = false;
    let finalResponseData = null;
    let assistantReply = "";
    let marketSearchStatus: "not_requested" | "available" | "unavailable" =
      "not_requested";

    for (let i = 0; i < 6; i++) {
      const res = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent?key=${geminiApiKey}`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ contents, tools: agentTools }),
        }
      );

      const data = await res.json();

      if (!res.ok || data.error) {
        const apiMsg = data.error?.message ?? JSON.stringify(data);
        throw new Error(`Gemini API Error (${res.status}): ${apiMsg}`);
      }

      const candidate = data.candidates?.[0]?.content;
      if (!candidate) {
        throw new Error(`Respons Gemini kosong: ${JSON.stringify(data)}`);
      }

      contents.push(candidate);

      const textParts = (candidate.parts ?? [])
        .filter((p: any) => typeof p.text === "string" && p.text.trim().length > 0)
        .map((p: any) => p.text.trim());
      if (textParts.length > 0) {
        assistantReply = textParts.join("\n");
      }

      const functionCallPart = candidate.parts?.find((p: any) => p.functionCall);
      if (!functionCallPart) {
        break;
      }

      const { name, args } = functionCallPart.functionCall;
      let toolResult: any = {};

      if (name === "get_inventory_overview") {
        let query = supabase
          .from("products")
          .select(
            "id, name, unit, buy_price, sell_price, stock, min_stock, wholesale_unit, wholesale_conversion, wholesale_price"
          )
          .eq("user_id", user_id)
          .eq("is_active", true)
          .order("stock", { ascending: true });

        const kw = (args?.keyword ?? "").toString().trim();
        if (kw) {
          query = query.ilike("name", `%${kw}%`);
        }

        const { data: products, error } = await query;
        if (error) throw error;

        const list = products ?? [];
        const critical = list.filter((p: any) => Number(p.stock) <= Number(p.min_stock));
        toolResult = {
          total_matched_products: list.length,
          critical_count: critical.length,
          critical_items: critical,
          all_items: list.slice(0, 30),
        };
      } else if (name === "check_available_cash") {
        const nowUtc = new Date();
        const wibOffsetMs = 7 * 60 * 60 * 1000;
        const wibNow = new Date(nowUtc.getTime() + wibOffsetMs);
        const startOfDayWib = new Date(
          Date.UTC(wibNow.getUTCFullYear(), wibNow.getUTCMonth(), wibNow.getUTCDate(), 0, 0, 0) - wibOffsetMs
        );
        const startIso = startOfDayWib.toISOString();

        const [txRes, debtsRes, debtPayRes, expRes] = await Promise.all([
          supabase.from("transactions").select("id, total_amount").eq("user_id", user_id).gte("created_at", startIso),
          supabase
            .from("customer_debts")
            .select("transaction_id, paid_amount")
            .eq("user_id", user_id)
            .not("transaction_id", "is", null),
          supabase.from("debt_payments").select("amount").eq("user_id", user_id).gte("created_at", startIso),
          supabase.from("expenses").select("amount").eq("user_id", user_id).gte("created_at", startIso),
        ]);

        const kasbonMap = new Map<string, number>();
        for (const d of debtsRes.data ?? []) {
          if (d.transaction_id) kasbonMap.set(d.transaction_id, Number(d.paid_amount ?? 0));
        }

        let totalCashSales = 0;
        for (const tx of txRes.data ?? []) {
          totalCashSales += kasbonMap.has(tx.id) ? (kasbonMap.get(tx.id) ?? 0) : Number(tx.total_amount ?? 0);
        }

        const totalDebtPaid = (debtPayRes.data ?? []).reduce((s: number, p: any) => s + Number(p.amount ?? 0), 0);
        const totalExpenses = (expRes.data ?? []).reduce((s: number, e: any) => s + Number(e.amount ?? 0), 0);
        const netCashInDrawer = totalCashSales + totalDebtPaid - totalExpenses;
        const safeBudget = netCashInDrawer > 0 ? Math.floor(netCashInDrawer * 0.65) : 0;

        toolResult = {
          net_cash_in_drawer: netCashInDrawer,
          safe_budget_limit: safeBudget,
          total_cash_sales: totalCashSales,
          total_expenses: totalExpenses,
        };
      } else if (name === "match_suppliers") {
        const { data: suppliers, error } = await supabase
          .from("suppliers")
          .select("name, category, whatsapp_number, lead_time_days")
          .eq("user_id", user_id)
          .eq("is_active", true);
        if (error) throw error;
        toolResult = { suppliers: suppliers ?? [] };
      } else if (name === "check_market_price_trends") {
        const focus = (args?.commodity_focus ?? "sembako beras minyak goreng gula telur tepung").toString();

        let marketSummary = "";
        let marketSources: { title: string; uri: string }[] = [];
        marketSearchStatus = "unavailable";

        try {
          const searchRes = await fetch(
            `https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent?key=${geminiApiKey}`,
            {
              method: "POST",
              headers: { "Content-Type": "application/json" },
              body: JSON.stringify({
                contents: [
                  {
                    role: "user",
                    parts: [
                      {
                        text: `Sebutkan tren komoditas sembako Indonesia (${focus}) yang harganya cenderung naik dan turun terbaru saat ini beserta kisaran harga pasar per kg/liter secara singkat.`,
                      },
                    ],
                  },
                ],
                tools: [{ google_search: {} }],
              }),
            }
          );

          const searchJson = await searchRes.json();
          const candidate = searchJson.candidates?.[0];
          const groundingChunks =
            candidate?.groundingMetadata?.groundingChunks ?? [];
          const sources = groundingChunks
            .map((chunk: any) => chunk.web)
            .filter((web: any) => typeof web?.uri === "string")
            .map((web: any) => ({
              title: (web.title ?? web.uri).toString(),
              uri: web.uri.toString(),
            }));

          if (!searchRes.ok || searchJson.error) {
            console.error(
              "Google Search grounding request failed.",
              searchRes.status,
            );
          } else {
            marketSummary =
              candidate?.content?.parts
                ?.map((part: any) => part.text ?? "")
                .join(" ")
                .trim() ?? "";
            marketSources = sources;

            if (marketSummary && sources.length > 0) {
              marketSearchStatus = "available";
            } else {
              console.warn(
                "Google Search grounding returned no verifiable results.",
              );
            }
          }
        } catch (error) {
          console.error("Google Search grounding request failed.", error);
        }

        toolResult = {
          query_focus: focus,
          market_search_status: marketSearchStatus,
          market_price_report:
            marketSearchStatus === "available" ? marketSummary : null,
          sources: marketSources,
          message:
            marketSearchStatus === "available"
              ? "Data tren pasar berasal dari hasil pencarian web terverifikasi."
              : "Pencarian web real-time gagal atau tidak mengembalikan sumber yang dapat diverifikasi. Jangan menyebutkan tren atau harga pasar terkini berdasarkan perkiraan.",
        };
      } else if (name === "save_restock_draft") {
        await supabase
          .from("agent_recommendations")
          .update({ status: "rejected" })
          .eq("user_id", user_id)
          .eq("status", "pending_approval");

        const { data: inserted, error } = await supabase
          .from("agent_recommendations")
          .insert({
            user_id,
            run_id: runId,
            status: "pending_approval",
            reasoning_summary: args.reasoning_summary,
            cash_snapshot: args.cash_snapshot,
            total_cost: args.total_cost,
            items_payload: args.items_payload,
          })
          .select()
          .single();

        if (error) throw error;
        draftSaved = true;
        finalResponseData = inserted;
        if (!assistantReply) {
          assistantReply = args.reasoning_summary;
        }
        toolResult = { status: "DRAFT_SAVED", recommendation_id: inserted.id };
      }

      await logToolStep(name, args ?? {}, toolResult);

      contents.push({
        role: "user",
        parts: [{ functionResponse: { name, response: toolResult } }],
      });

      if (draftSaved) break;
    }

    if (marketSearchStatus === "unavailable") {
      assistantReply =
        "Saya tidak dapat mengakses atau memverifikasi pencarian internet real-time saat ini. Demi menghindari informasi yang menyesatkan, saya tidak akan menyebutkan tren maupun harga pasar terkini berdasarkan perkiraan. Silakan coba lagi nanti atau periksa sumber harga resmi.";
    }

    return new Response(
      JSON.stringify({
        success: true,
        run_id: runId,
        draft_saved: draftSaved,
        assistant_reply: assistantReply,
        market_search_status: marketSearchStatus,
        recommendation: finalResponseData,
      }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err) {
    console.error("Agent Error:", err);
    return new Response(
      JSON.stringify({ success: false, error: (err as Error).message }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});