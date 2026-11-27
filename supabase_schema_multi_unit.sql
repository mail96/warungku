-- ==============================================================================
-- SKEMA MULTI-SATUAN (GROSIR / DUSAN VS ECERAN) & KONVERSI STOK OTOMATIS
-- Jalankan query ini di SQL Editor Supabase Anda.
-- ==============================================================================

-- 1. Tambahkan kolom multi-satuan ke tabel products jika belum ada
ALTER TABLE public.products 
ADD COLUMN IF NOT EXISTS wholesale_unit TEXT DEFAULT NULL,
ADD COLUMN IF NOT EXISTS wholesale_conversion INT DEFAULT NULL,
ADD COLUMN IF NOT EXISTS wholesale_price BIGINT DEFAULT NULL,
ADD COLUMN IF NOT EXISTS wholesale_barcode TEXT DEFAULT NULL;

-- 2. Buat index untuk pencarian cepat barcode kardus/grosir
CREATE INDEX IF NOT EXISTS idx_products_wholesale_barcode ON public.products(wholesale_barcode);

-- 3. Tambahkan kolom is_wholesale dan unit_name pada transaction_items jika belum ada
ALTER TABLE public.transaction_items
ADD COLUMN IF NOT EXISTS is_wholesale BOOLEAN DEFAULT false,
ADD COLUMN IF NOT EXISTS unit_name TEXT DEFAULT NULL;

-- 4. Perbarui / Pasang fungsi RPC atomik process_checkout yang mendukung penjualan grosir & eceran
CREATE OR REPLACE FUNCTION public.process_checkout(
    p_items JSONB,
    p_payment_amount BIGINT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_transaction_id UUID;
    v_total_amount BIGINT := 0;
    v_total_profit BIGINT := 0;
    v_change_amount BIGINT := 0;
    v_item JSONB;
    v_product RECORD;
    v_qty INT;
    v_is_wholesale BOOLEAN;
    v_unit_name TEXT;
    v_sell_price BIGINT;
    v_buy_price BIGINT;
    v_deduct_stock INT;
    v_subtotal BIGINT;
    v_profit BIGINT;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Pengguna belum terautentikasi';
    END IF;

    -- A. Buat record transaksi penjualan baru
    INSERT INTO public.transactions (
        user_id,
        total_amount,
        total_profit,
        payment_amount,
        change_amount
    ) VALUES (
        v_user_id,
        0,
        0,
        p_payment_amount,
        0
    ) RETURNING id INTO v_transaction_id;

    -- B. Loop setiap item di keranjang belanja
    FOR v_item IN SELECT * FROM jsonb_array_elements(p_items)
    LOOP
        v_qty := (v_item->>'qty')::INT;
        v_is_wholesale := COALESCE((v_item->>'is_wholesale')::BOOLEAN, false);

        IF v_qty <= 0 THEN
            RAISE EXCEPTION 'Jumlah pembelian harus lebih dari 0';
        END IF;

        -- Ambil data produk terbaru & kunci baris (pessimistic lock)
        SELECT * INTO v_product
        FROM public.products
        WHERE id = (v_item->>'product_id')::UUID
          AND user_id = v_user_id
          AND is_active = true
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Produk tidak ditemukan atau sudah tidak aktif';
        END IF;

        -- Tentukan harga & konversi stok berdasarkan mode penjualan (Grosir vs Eceran)
        IF v_is_wholesale THEN
            IF v_product.wholesale_conversion IS NULL OR v_product.wholesale_conversion <= 0 THEN
                RAISE EXCEPTION 'Produk % belum dikonfigurasi untuk satuan grosir', v_product.name;
            END IF;

            v_unit_name := COALESCE(v_product.wholesale_unit, 'dus');
            v_sell_price := COALESCE(v_product.wholesale_price, v_product.sell_price * v_product.wholesale_conversion);
            v_buy_price := v_product.buy_price * v_product.wholesale_conversion;
            v_deduct_stock := v_qty * v_product.wholesale_conversion;
        ELSE
            v_unit_name := v_product.unit;
            v_sell_price := v_product.sell_price;
            v_buy_price := v_product.buy_price;
            v_deduct_stock := v_qty;
        END IF;

        -- Validasi stok fisik satuan dasar
        IF v_product.stock < v_deduct_stock THEN
            RAISE EXCEPTION 'Stok tidak mencukupi untuk % (butuh % %, tersisa % %)', 
                v_product.name, 
                v_deduct_stock, 
                v_product.unit, 
                v_product.stock, 
                v_product.unit;
        END IF;

        -- Hitung subtotal dan laba bersih penjualan
        v_subtotal := v_sell_price * v_qty;
        v_profit := (v_sell_price - v_buy_price) * v_qty;

        v_total_amount := v_total_amount + v_subtotal;
        v_total_profit := v_total_profit + v_profit;

        -- Potong stok produk di database
        UPDATE public.products
        SET stock = stock - v_deduct_stock,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_product.id;

        -- Catat rincian transaksi barang
        INSERT INTO public.transaction_items (
            transaction_id,
            product_id,
            qty,
            buy_price_at_sale,
            sell_price_at_sale,
            is_wholesale,
            unit_name
        ) VALUES (
            v_transaction_id,
            v_product.id,
            v_qty,
            v_buy_price,
            v_sell_price,
            v_is_wholesale,
            v_unit_name
        );
    END LOOP;

    -- Validasi uang pembayaran kasir
    IF p_payment_amount < v_total_amount THEN
        RAISE EXCEPTION 'Uang pembayaran (Rp %) kurang dari total belanja (Rp %)', p_payment_amount, v_total_amount;
    END IF;

    v_change_amount := p_payment_amount - v_total_amount;

    -- Perbarui total transaksi
    UPDATE public.transactions
    SET total_amount = v_total_amount,
        total_profit = v_total_profit,
        change_amount = v_change_amount
    WHERE id = v_transaction_id;

    RETURN jsonb_build_object(
        'transaction_id', v_transaction_id,
        'total_amount', v_total_amount,
        'total_profit', v_total_profit,
        'payment_amount', p_payment_amount,
        'change_amount', v_change_amount
    );
END;
$$;
