CREATE TABLE IF NOT EXISTS public.stock_movements (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL DEFAULT auth.uid()
        REFERENCES auth.users(id) ON DELETE CASCADE,
    product_id UUID REFERENCES public.products(id) ON DELETE SET NULL,
    product_name TEXT NOT NULL,
    unit TEXT NOT NULL,
    quantity_change INTEGER NOT NULL CHECK (quantity_change <> 0),
    stock_before INTEGER NOT NULL CHECK (stock_before >= 0),
    stock_after INTEGER NOT NULL CHECK (stock_after >= 0),
    reason TEXT NOT NULL CHECK (
        reason IN (
            'sale',
            'restock',
            'manual_adjustment',
            'product_created',
            'product_archived',
            'approved_restock'
        )
    ),
    notes TEXT,
    reference_id UUID,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_stock_movements_user_created_at
    ON public.stock_movements (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_stock_movements_product_created_at
    ON public.stock_movements (product_id, created_at DESC);

ALTER TABLE public.stock_movements ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own stock movements"
    ON public.stock_movements;
CREATE POLICY "Users can view their own stock movements"
    ON public.stock_movements FOR SELECT
    TO authenticated
    USING (auth.uid() = user_id);

GRANT SELECT ON public.stock_movements TO authenticated;

CREATE TABLE IF NOT EXISTS public.cash_closures (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL DEFAULT auth.uid()
        REFERENCES auth.users(id) ON DELETE CASCADE,
    closure_date DATE NOT NULL,
    opening_cash BIGINT NOT NULL CHECK (opening_cash >= 0),
    total_cash_in BIGINT NOT NULL CHECK (total_cash_in >= 0),
    total_expenses BIGINT NOT NULL CHECK (total_expenses >= 0),
    expected_cash BIGINT NOT NULL CHECK (expected_cash >= 0),
    counted_cash BIGINT NOT NULL CHECK (counted_cash >= 0),
    difference BIGINT NOT NULL,
    notes TEXT,
    closed_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    UNIQUE (user_id, closure_date)
);

CREATE INDEX IF NOT EXISTS idx_cash_closures_user_date
    ON public.cash_closures (user_id, closure_date DESC);

ALTER TABLE public.cash_closures ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own cash closures"
    ON public.cash_closures;
CREATE POLICY "Users can view their own cash closures"
    ON public.cash_closures FOR SELECT
    TO authenticated
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own cash closures"
    ON public.cash_closures;
CREATE POLICY "Users can insert their own cash closures"
    ON public.cash_closures FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own cash closures"
    ON public.cash_closures;
CREATE POLICY "Users can update their own cash closures"
    ON public.cash_closures FOR UPDATE
    TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

GRANT SELECT, INSERT, UPDATE ON public.cash_closures TO authenticated;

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

CREATE OR REPLACE FUNCTION public.restock_product(
    p_product_id UUID,
    p_added_qty INTEGER,
    p_new_buy_price BIGINT,
    p_new_sell_price BIGINT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_product RECORD;
    v_new_stock INTEGER;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Pengguna belum terautentikasi';
    END IF;
    IF p_added_qty <= 0 THEN
        RAISE EXCEPTION 'Jumlah kulakan harus lebih dari 0';
    END IF;

    SELECT * INTO v_product
    FROM public.products
    WHERE id = p_product_id
      AND user_id = v_user_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Produk tidak ditemukan';
    END IF;

    v_new_stock := v_product.stock + p_added_qty;

    UPDATE public.products
    SET stock = v_new_stock,
        buy_price = p_new_buy_price,
        sell_price = COALESCE(p_new_sell_price, sell_price),
        updated_at = timezone('utc'::text, now())
    WHERE id = p_product_id;

    INSERT INTO public.stock_movements (
        user_id,
        product_id,
        product_name,
        unit,
        quantity_change,
        stock_before,
        stock_after,
        reason
    ) VALUES (
        v_user_id,
        p_product_id,
        v_product.name,
        v_product.unit,
        p_added_qty,
        v_product.stock,
        v_new_stock,
        'restock'
    );

    RETURN jsonb_build_object(
        'id', p_product_id,
        'stock', v_new_stock
    );
END;
$$;

REVOKE ALL ON FUNCTION public.restock_product(UUID, INTEGER, BIGINT, BIGINT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.restock_product(UUID, INTEGER, BIGINT, BIGINT) TO authenticated;

CREATE OR REPLACE FUNCTION public.create_product_with_stock_history(
    p_name TEXT,
    p_barcode TEXT,
    p_unit TEXT,
    p_buy_price BIGINT,
    p_sell_price BIGINT,
    p_stock INTEGER,
    p_min_stock INTEGER,
    p_wholesale_unit TEXT DEFAULT NULL,
    p_wholesale_conversion INTEGER DEFAULT NULL,
    p_wholesale_price BIGINT DEFAULT NULL,
    p_wholesale_barcode TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_product_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Pengguna belum terautentikasi';
    END IF;
    IF length(trim(p_name)) = 0 THEN
        RAISE EXCEPTION 'Nama barang wajib diisi';
    END IF;
    IF p_stock < 0 OR p_min_stock < 0 THEN
        RAISE EXCEPTION 'Stok dan batas minimum tidak boleh negatif';
    END IF;

    INSERT INTO public.products (
        user_id,
        name,
        barcode,
        unit,
        buy_price,
        sell_price,
        stock,
        min_stock,
        wholesale_unit,
        wholesale_conversion,
        wholesale_price,
        wholesale_barcode
    ) VALUES (
        v_user_id,
        trim(p_name),
        nullif(trim(p_barcode), ''),
        coalesce(nullif(trim(p_unit), ''), 'pcs'),
        p_buy_price,
        p_sell_price,
        p_stock,
        p_min_stock,
        nullif(trim(p_wholesale_unit), ''),
        p_wholesale_conversion,
        p_wholesale_price,
        nullif(trim(p_wholesale_barcode), '')
    ) RETURNING id INTO v_product_id;

    IF p_stock > 0 THEN
        INSERT INTO public.stock_movements (
            user_id,
            product_id,
            product_name,
            unit,
            quantity_change,
            stock_before,
            stock_after,
            reason
        ) VALUES (
            v_user_id,
            v_product_id,
            trim(p_name),
            coalesce(nullif(trim(p_unit), ''), 'pcs'),
            p_stock,
            0,
            p_stock,
            'product_created'
        );
    END IF;

    RETURN v_product_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_product_with_stock_history(
    TEXT, TEXT, TEXT, BIGINT, BIGINT, INTEGER, INTEGER,
    TEXT, INTEGER, BIGINT, TEXT
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_product_with_stock_history(
    TEXT, TEXT, TEXT, BIGINT, BIGINT, INTEGER, INTEGER,
    TEXT, INTEGER, BIGINT, TEXT
) TO authenticated;

CREATE OR REPLACE FUNCTION public.update_product_with_stock_history(
    p_product_id UUID,
    p_name TEXT,
    p_barcode TEXT,
    p_unit TEXT,
    p_buy_price BIGINT,
    p_sell_price BIGINT,
    p_stock INTEGER,
    p_min_stock INTEGER,
    p_wholesale_unit TEXT DEFAULT NULL,
    p_wholesale_conversion INTEGER DEFAULT NULL,
    p_wholesale_price BIGINT DEFAULT NULL,
    p_wholesale_barcode TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_product RECORD;
    v_quantity_change INTEGER;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Pengguna belum terautentikasi';
    END IF;
    IF length(trim(p_name)) = 0 THEN
        RAISE EXCEPTION 'Nama barang wajib diisi';
    END IF;
    IF p_stock < 0 OR p_min_stock < 0 THEN
        RAISE EXCEPTION 'Stok dan batas minimum tidak boleh negatif';
    END IF;

    SELECT * INTO v_product
    FROM public.products
    WHERE id = p_product_id
      AND user_id = v_user_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Produk tidak ditemukan';
    END IF;

    v_quantity_change := p_stock - v_product.stock;

    UPDATE public.products
    SET name = trim(p_name),
        barcode = nullif(trim(p_barcode), ''),
        unit = coalesce(nullif(trim(p_unit), ''), 'pcs'),
        buy_price = p_buy_price,
        sell_price = p_sell_price,
        stock = p_stock,
        min_stock = p_min_stock,
        wholesale_unit = nullif(trim(p_wholesale_unit), ''),
        wholesale_conversion = p_wholesale_conversion,
        wholesale_price = p_wholesale_price,
        wholesale_barcode = nullif(trim(p_wholesale_barcode), ''),
        updated_at = timezone('utc'::text, now())
    WHERE id = p_product_id;

    IF v_quantity_change <> 0 THEN
        INSERT INTO public.stock_movements (
            user_id,
            product_id,
            product_name,
            unit,
            quantity_change,
            stock_before,
            stock_after,
            reason,
            notes
        ) VALUES (
            v_user_id,
            p_product_id,
            trim(p_name),
            coalesce(nullif(trim(p_unit), ''), 'pcs'),
            v_quantity_change,
            v_product.stock,
            p_stock,
            'manual_adjustment',
            'Perubahan stok melalui formulir barang'
        );
    END IF;

    RETURN jsonb_build_object(
        'id', p_product_id,
        'stock', p_stock,
        'quantity_change', v_quantity_change
    );
END;
$$;

REVOKE ALL ON FUNCTION public.update_product_with_stock_history(
    UUID, TEXT, TEXT, TEXT, BIGINT, BIGINT, INTEGER, INTEGER,
    TEXT, INTEGER, BIGINT, TEXT
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_product_with_stock_history(
    UUID, TEXT, TEXT, TEXT, BIGINT, BIGINT, INTEGER, INTEGER,
    TEXT, INTEGER, BIGINT, TEXT
) TO authenticated;

CREATE OR REPLACE FUNCTION public.archive_product_with_stock_history(
    p_product_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_product RECORD;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Pengguna belum terautentikasi';
    END IF;

    SELECT * INTO v_product
    FROM public.products
    WHERE id = p_product_id
      AND user_id = v_user_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Produk tidak ditemukan';
    END IF;

    UPDATE public.products
    SET is_active = false,
        updated_at = timezone('utc'::text, now())
    WHERE id = p_product_id;

    IF v_product.stock <> 0 THEN
        INSERT INTO public.stock_movements (
            user_id,
            product_id,
            product_name,
            unit,
            quantity_change,
            stock_before,
            stock_after,
            reason,
            notes
        ) VALUES (
            v_user_id,
            p_product_id,
            v_product.name,
            v_product.unit,
            -v_product.stock,
            v_product.stock,
            0,
            'product_archived',
            'Stok dikeluarkan saat barang diarsipkan'
        );

        UPDATE public.products
        SET stock = 0
        WHERE id = p_product_id;
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.archive_product_with_stock_history(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.archive_product_with_stock_history(UUID) TO authenticated;
