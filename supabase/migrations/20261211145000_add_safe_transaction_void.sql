ALTER TABLE public.transactions
    ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'completed',
    ADD COLUMN IF NOT EXISTS void_reason TEXT,
    ADD COLUMN IF NOT EXISTS voided_at TIMESTAMPTZ;

ALTER TABLE public.transactions
    DROP CONSTRAINT IF EXISTS transactions_status_check;
ALTER TABLE public.transactions
    ADD CONSTRAINT transactions_status_check
    CHECK (status IN ('completed', 'voided'));

ALTER TABLE public.transaction_items
    ADD COLUMN IF NOT EXISTS stock_quantity INTEGER;

UPDATE public.transaction_items AS item
SET stock_quantity = CASE
    WHEN COALESCE(item.is_wholesale, false) THEN
        item.qty * COALESCE(product.wholesale_conversion, 1)
    ELSE item.qty
END
FROM public.products AS product
WHERE item.product_id = product.id
  AND item.stock_quantity IS NULL;

UPDATE public.transaction_items
SET stock_quantity = qty
WHERE stock_quantity IS NULL;

ALTER TABLE public.transaction_items
    ALTER COLUMN stock_quantity SET NOT NULL,
    ALTER COLUMN stock_quantity SET DEFAULT 1;

ALTER TABLE public.transaction_items
    DROP CONSTRAINT IF EXISTS transaction_items_stock_quantity_check;
ALTER TABLE public.transaction_items
    ADD CONSTRAINT transaction_items_stock_quantity_check
    CHECK (stock_quantity > 0);

ALTER TABLE public.stock_movements
    DROP CONSTRAINT IF EXISTS stock_movements_reason_check;
ALTER TABLE public.stock_movements
    ADD CONSTRAINT stock_movements_reason_check
    CHECK (
        reason IN (
            'sale',
            'sale_voided',
            'restock',
            'manual_adjustment',
            'product_created',
            'product_archived',
            'approved_restock'
        )
    );

ALTER TABLE public.customer_debts
    DROP CONSTRAINT IF EXISTS customer_debts_status_check;
ALTER TABLE public.customer_debts
    ADD CONSTRAINT customer_debts_status_check
    CHECK (status IN ('unpaid', 'partial', 'paid', 'cancelled'));

CREATE OR REPLACE FUNCTION public.process_checkout(
    p_items JSONB,
    p_payment_amount BIGINT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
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

    FOR v_item IN SELECT * FROM jsonb_array_elements(p_items)
    LOOP
        v_qty := (v_item->>'qty')::INT;
        v_is_wholesale := COALESCE((v_item->>'is_wholesale')::BOOLEAN, false);

        IF v_qty <= 0 THEN
            RAISE EXCEPTION 'Jumlah pembelian harus lebih dari 0';
        END IF;

        SELECT * INTO v_product
        FROM public.products
        WHERE id = (v_item->>'product_id')::UUID
          AND user_id = v_user_id
          AND is_active = true
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Produk tidak ditemukan atau sudah tidak aktif';
        END IF;

        IF v_is_wholesale THEN
            IF v_product.wholesale_conversion IS NULL
                OR v_product.wholesale_conversion <= 0 THEN
                RAISE EXCEPTION 'Produk % belum dikonfigurasi untuk satuan grosir',
                    v_product.name;
            END IF;

            v_unit_name := COALESCE(v_product.wholesale_unit, 'dus');
            v_sell_price := COALESCE(
                v_product.wholesale_price,
                v_product.sell_price * v_product.wholesale_conversion
            );
            v_buy_price := v_product.buy_price * v_product.wholesale_conversion;
            v_deduct_stock := v_qty * v_product.wholesale_conversion;
        ELSE
            v_unit_name := v_product.unit;
            v_sell_price := v_product.sell_price;
            v_buy_price := v_product.buy_price;
            v_deduct_stock := v_qty;
        END IF;

        IF v_product.stock < v_deduct_stock THEN
            RAISE EXCEPTION 'Stok tidak mencukupi untuk % (butuh % %, tersisa % %)',
                v_product.name,
                v_deduct_stock,
                v_product.unit,
                v_product.stock,
                v_product.unit;
        END IF;

        v_subtotal := v_sell_price * v_qty;
        v_profit := (v_sell_price - v_buy_price) * v_qty;

        v_total_amount := v_total_amount + v_subtotal;
        v_total_profit := v_total_profit + v_profit;

        UPDATE public.products
        SET stock = stock - v_deduct_stock,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_product.id;

        INSERT INTO public.stock_movements (
            user_id,
            product_id,
            product_name,
            unit,
            quantity_change,
            stock_before,
            stock_after,
            reason,
            reference_id
        ) VALUES (
            v_user_id,
            v_product.id,
            v_product.name,
            v_product.unit,
            -v_deduct_stock,
            v_product.stock,
            v_product.stock - v_deduct_stock,
            'sale',
            v_transaction_id
        );

        INSERT INTO public.transaction_items (
            transaction_id,
            product_id,
            qty,
            buy_price_at_sale,
            sell_price_at_sale,
            is_wholesale,
            unit_name,
            stock_quantity
        ) VALUES (
            v_transaction_id,
            v_product.id,
            v_qty,
            v_buy_price,
            v_sell_price,
            v_is_wholesale,
            v_unit_name,
            v_deduct_stock
        );
    END LOOP;

    IF p_payment_amount < v_total_amount THEN
        RAISE EXCEPTION 'Uang pembayaran (Rp %) kurang dari total belanja (Rp %)',
            p_payment_amount,
            v_total_amount;
    END IF;

    v_change_amount := p_payment_amount - v_total_amount;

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

REVOKE ALL ON FUNCTION public.process_checkout(JSONB, BIGINT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.process_checkout(JSONB, BIGINT) TO authenticated;

CREATE OR REPLACE FUNCTION public.void_transaction(
    p_transaction_id UUID,
    p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_transaction RECORD;
    v_item RECORD;
    v_product RECORD;
    v_debt RECORD;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Pengguna belum terautentikasi';
    END IF;
    IF length(trim(p_reason)) = 0 THEN
        RAISE EXCEPTION 'Alasan pembatalan wajib diisi';
    END IF;

    SELECT * INTO v_transaction
    FROM public.transactions
    WHERE id = p_transaction_id
      AND user_id = v_user_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Transaksi tidak ditemukan';
    END IF;
    IF v_transaction.status <> 'completed' THEN
        RAISE EXCEPTION 'Transaksi ini sudah dibatalkan sebelumnya';
    END IF;

    SELECT * INTO v_debt
    FROM public.customer_debts
    WHERE transaction_id = p_transaction_id
      AND user_id = v_user_id
    FOR UPDATE;

    IF FOUND AND COALESCE(v_debt.paid_amount, 0) > 0 THEN
        RAISE EXCEPTION 'Transaksi kasbon tidak dapat dibatalkan setelah ada pembayaran';
    END IF;

    FOR v_item IN
        SELECT *
        FROM public.transaction_items
        WHERE transaction_id = p_transaction_id
        FOR UPDATE
    LOOP
        IF v_item.product_id IS NULL THEN
            RAISE EXCEPTION 'Produk pada transaksi sudah tidak tersedia';
        END IF;

        SELECT * INTO v_product
        FROM public.products
        WHERE id = v_item.product_id
          AND user_id = v_user_id
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Produk pada transaksi sudah tidak tersedia';
        END IF;

        UPDATE public.products
        SET stock = stock + v_item.stock_quantity,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_product.id;

        INSERT INTO public.stock_movements (
            user_id,
            product_id,
            product_name,
            unit,
            quantity_change,
            stock_before,
            stock_after,
            reason,
            notes,
            reference_id
        ) VALUES (
            v_user_id,
            v_product.id,
            v_product.name,
            v_product.unit,
            v_item.stock_quantity,
            v_product.stock,
            v_product.stock + v_item.stock_quantity,
            'sale_voided',
            trim(p_reason),
            p_transaction_id
        );
    END LOOP;

    IF v_debt.id IS NOT NULL THEN
        UPDATE public.customer_debts
        SET status = 'cancelled',
            paid_amount = 0,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_debt.id;
    END IF;

    UPDATE public.transactions
    SET status = 'voided',
        void_reason = trim(p_reason),
        voided_at = timezone('utc'::text, now())
    WHERE id = p_transaction_id;

    RETURN jsonb_build_object(
        'transaction_id', p_transaction_id,
        'status', 'voided'
    );
END;
$$;

REVOKE ALL ON FUNCTION public.void_transaction(UUID, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.void_transaction(UUID, TEXT) TO authenticated;
