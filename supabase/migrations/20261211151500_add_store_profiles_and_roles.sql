CREATE TABLE IF NOT EXISTS public.store_profiles (
    owner_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    store_name TEXT NOT NULL CHECK (length(trim(store_name)) > 0),
    owner_name TEXT,
    address TEXT,
    phone TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE TABLE IF NOT EXISTS public.store_members (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT NOT NULL,
    role TEXT NOT NULL CHECK (role IN ('owner', 'cashier')),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    UNIQUE (owner_id, user_id),
    UNIQUE (owner_id, email)
);

CREATE INDEX IF NOT EXISTS idx_store_members_user
    ON public.store_members (user_id, is_active);

INSERT INTO public.store_profiles (owner_id, store_name)
SELECT id, COALESCE(NULLIF(trim(raw_user_meta_data->>'store_name'), ''), 'Warung Saya')
FROM auth.users
ON CONFLICT (owner_id) DO NOTHING;

INSERT INTO public.store_members (owner_id, user_id, email, role)
SELECT id, id, email, 'owner'
FROM auth.users
ON CONFLICT (owner_id, user_id) DO NOTHING;

CREATE OR REPLACE FUNCTION public.handle_new_store_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    INSERT INTO public.store_profiles (owner_id, store_name)
    VALUES (
        NEW.id,
        COALESCE(
            NULLIF(trim(NEW.raw_user_meta_data->>'store_name'), ''),
            'Warung Saya'
        )
    )
    ON CONFLICT (owner_id) DO NOTHING;

    INSERT INTO public.store_members (
        owner_id,
        user_id,
        email,
        role
    )
    VALUES (
        NEW.id,
        NEW.id,
        COALESCE(NEW.email, ''),
        'owner'
    )
    ON CONFLICT (owner_id, user_id) DO NOTHING;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created_store
    ON auth.users;
CREATE TRIGGER on_auth_user_created_store
    AFTER INSERT ON auth.users
    FOR EACH ROW
    EXECUTE FUNCTION public.handle_new_store_user();

CREATE OR REPLACE FUNCTION public.current_store_owner_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
    SELECT COALESCE(
        (
            SELECT m.owner_id
            FROM public.store_members m
            WHERE m.user_id = auth.uid()
              AND m.is_active = TRUE
            LIMIT 1
        ),
        auth.uid()
    );
$$;

CREATE OR REPLACE FUNCTION public.is_store_owner(p_owner_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
    SELECT auth.uid() = p_owner_id;
$$;

CREATE OR REPLACE FUNCTION public.is_store_member(p_owner_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.store_members m
        WHERE m.owner_id = p_owner_id
          AND m.user_id = auth.uid()
          AND m.is_active = TRUE
    );
$$;

CREATE OR REPLACE FUNCTION public.is_store_cashier(p_owner_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.store_members m
        WHERE m.owner_id = p_owner_id
          AND m.user_id = auth.uid()
          AND m.role = 'cashier'
          AND m.is_active = TRUE
    );
$$;

REVOKE ALL ON FUNCTION public.current_store_owner_id() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.is_store_owner(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.is_store_member(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.is_store_cashier(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.current_store_owner_id() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_store_owner(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_store_member(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_store_cashier(UUID) TO authenticated;

ALTER TABLE public.store_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.store_members ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Store profiles are readable by members"
    ON public.store_profiles;
CREATE POLICY "Store profiles are readable by members"
    ON public.store_profiles FOR SELECT
    TO authenticated
    USING (public.is_store_member(owner_id));

DROP POLICY IF EXISTS "Owners can update their store profile"
    ON public.store_profiles;
CREATE POLICY "Owners can update their store profile"
    ON public.store_profiles FOR UPDATE
    TO authenticated
    USING (public.is_store_owner(owner_id))
    WITH CHECK (public.is_store_owner(owner_id));

DROP POLICY IF EXISTS "Owners can insert their store profile"
    ON public.store_profiles;
CREATE POLICY "Owners can insert their store profile"
    ON public.store_profiles FOR INSERT
    TO authenticated
    WITH CHECK (public.is_store_owner(owner_id));

DROP POLICY IF EXISTS "Members can view their membership"
    ON public.store_members;
CREATE POLICY "Members can view their membership"
    ON public.store_members FOR SELECT
    TO authenticated
    USING (
        user_id = auth.uid()
        OR public.is_store_owner(owner_id)
    );

DROP POLICY IF EXISTS "Owners can manage store members"
    ON public.store_members;
CREATE POLICY "Owners can manage store members"
    ON public.store_members FOR ALL
    TO authenticated
    USING (public.is_store_owner(owner_id))
    WITH CHECK (public.is_store_owner(owner_id));

GRANT SELECT ON public.store_profiles TO authenticated;
GRANT INSERT, UPDATE ON public.store_profiles TO authenticated;
GRANT SELECT ON public.store_members TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.store_members TO authenticated;

ALTER TABLE public.products
    ALTER COLUMN user_id SET DEFAULT public.current_store_owner_id();
ALTER TABLE public.transactions
    ALTER COLUMN user_id SET DEFAULT public.current_store_owner_id();
ALTER TABLE public.customers
    ALTER COLUMN user_id SET DEFAULT public.current_store_owner_id();
ALTER TABLE public.customer_debts
    ALTER COLUMN user_id SET DEFAULT public.current_store_owner_id();
ALTER TABLE public.debt_payments
    ALTER COLUMN user_id SET DEFAULT public.current_store_owner_id();
ALTER TABLE public.expenses
    ALTER COLUMN user_id SET DEFAULT public.current_store_owner_id();
ALTER TABLE public.digital_sales
    ALTER COLUMN user_id SET DEFAULT public.current_store_owner_id();
ALTER TABLE public.suppliers
    ALTER COLUMN user_id SET DEFAULT public.current_store_owner_id();
ALTER TABLE public.stock_movements
    ALTER COLUMN user_id SET DEFAULT public.current_store_owner_id();
ALTER TABLE public.cash_closures
    ALTER COLUMN user_id SET DEFAULT public.current_store_owner_id();

DROP POLICY IF EXISTS "Users can view their own products" ON public.products;
CREATE POLICY "Store members can view products"
    ON public.products FOR SELECT TO authenticated
    USING (public.is_store_member(user_id));

DROP POLICY IF EXISTS "Users can insert their own products" ON public.products;
CREATE POLICY "Owners can insert products"
    ON public.products FOR INSERT TO authenticated
    WITH CHECK (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can update their own products" ON public.products;
CREATE POLICY "Owners can update products"
    ON public.products FOR UPDATE TO authenticated
    USING (public.is_store_owner(user_id))
    WITH CHECK (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can delete their own products" ON public.products;
CREATE POLICY "Owners can delete products"
    ON public.products FOR DELETE TO authenticated
    USING (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can view their own transactions" ON public.transactions;
CREATE POLICY "Store members can view transactions"
    ON public.transactions FOR SELECT TO authenticated
    USING (public.is_store_member(user_id));

DROP POLICY IF EXISTS "Users can insert their own transactions" ON public.transactions;
CREATE POLICY "Store members can insert transactions"
    ON public.transactions FOR INSERT TO authenticated
    WITH CHECK (public.is_store_member(user_id));

DROP POLICY IF EXISTS "Users can update their own transactions" ON public.transactions;
CREATE POLICY "Owners can update transactions"
    ON public.transactions FOR UPDATE TO authenticated
    USING (public.is_store_owner(user_id))
    WITH CHECK (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can delete their own transactions" ON public.transactions;
CREATE POLICY "Owners can delete transactions"
    ON public.transactions FOR DELETE TO authenticated
    USING (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can view their own transaction items"
    ON public.transaction_items;
CREATE POLICY "Store members can view transaction items"
    ON public.transaction_items FOR SELECT TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.transactions t
            WHERE t.id = transaction_items.transaction_id
              AND public.is_store_member(t.user_id)
        )
    );

DROP POLICY IF EXISTS "Users can insert their own transaction items"
    ON public.transaction_items;
CREATE POLICY "Store members can insert transaction items"
    ON public.transaction_items FOR INSERT TO authenticated
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.transactions t
            WHERE t.id = transaction_items.transaction_id
              AND public.is_store_member(t.user_id)
        )
    );

DROP POLICY IF EXISTS "Users can update their own transaction items"
    ON public.transaction_items;
CREATE POLICY "Owners can update transaction items"
    ON public.transaction_items FOR UPDATE TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.transactions t
            WHERE t.id = transaction_items.transaction_id
              AND public.is_store_owner(t.user_id)
        )
    )
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.transactions t
            WHERE t.id = transaction_items.transaction_id
              AND public.is_store_owner(t.user_id)
        )
    );

DROP POLICY IF EXISTS "Users can delete their own transaction items"
    ON public.transaction_items;
CREATE POLICY "Owners can delete transaction items"
    ON public.transaction_items FOR DELETE TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.transactions t
            WHERE t.id = transaction_items.transaction_id
              AND public.is_store_owner(t.user_id)
        )
    );

DROP POLICY IF EXISTS "Users can view their own customers" ON public.customers;
CREATE POLICY "Store members can view customers"
    ON public.customers FOR SELECT TO authenticated
    USING (public.is_store_member(user_id));

DROP POLICY IF EXISTS "Users can insert their own customers" ON public.customers;
CREATE POLICY "Store members can insert customers"
    ON public.customers FOR INSERT TO authenticated
    WITH CHECK (public.is_store_member(user_id));

DROP POLICY IF EXISTS "Users can update their own customers" ON public.customers;
CREATE POLICY "Store members can update customers"
    ON public.customers FOR UPDATE TO authenticated
    USING (public.is_store_member(user_id))
    WITH CHECK (public.is_store_member(user_id));

DROP POLICY IF EXISTS "Users can delete their own customers" ON public.customers;
CREATE POLICY "Owners can delete customers"
    ON public.customers FOR DELETE TO authenticated
    USING (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can view their own debts" ON public.customer_debts;
CREATE POLICY "Store members can view debts"
    ON public.customer_debts FOR SELECT TO authenticated
    USING (public.is_store_member(user_id));

DROP POLICY IF EXISTS "Users can insert their own debts" ON public.customer_debts;
CREATE POLICY "Store members can insert debts"
    ON public.customer_debts FOR INSERT TO authenticated
    WITH CHECK (
        public.is_store_member(user_id)
        AND EXISTS (
            SELECT 1 FROM public.customers c
            WHERE c.id = customer_debts.customer_id
              AND public.is_store_member(c.user_id)
        )
    );

DROP POLICY IF EXISTS "Users can update their own debts" ON public.customer_debts;
CREATE POLICY "Store members can update debts"
    ON public.customer_debts FOR UPDATE TO authenticated
    USING (public.is_store_member(user_id))
    WITH CHECK (public.is_store_member(user_id));

DROP POLICY IF EXISTS "Users can delete their own debts" ON public.customer_debts;
CREATE POLICY "Owners can delete debts"
    ON public.customer_debts FOR DELETE TO authenticated
    USING (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can view their own debt payments"
    ON public.debt_payments;
CREATE POLICY "Store members can view debt payments"
    ON public.debt_payments FOR SELECT TO authenticated
    USING (public.is_store_member(user_id));

DROP POLICY IF EXISTS "Users can insert their own debt payments"
    ON public.debt_payments;
CREATE POLICY "Store members can insert debt payments"
    ON public.debt_payments FOR INSERT TO authenticated
    WITH CHECK (
        public.is_store_member(user_id)
        AND EXISTS (
            SELECT 1 FROM public.customer_debts d
            WHERE d.id = debt_payments.debt_id
              AND public.is_store_member(d.user_id)
        )
    );

DROP POLICY IF EXISTS "Users can update their own debt payments"
    ON public.debt_payments;
CREATE POLICY "Owners can update debt payments"
    ON public.debt_payments FOR UPDATE TO authenticated
    USING (public.is_store_owner(user_id))
    WITH CHECK (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can delete their own debt payments"
    ON public.debt_payments;
CREATE POLICY "Owners can delete debt payments"
    ON public.debt_payments FOR DELETE TO authenticated
    USING (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can view their own expenses" ON public.expenses;
CREATE POLICY "Store members can view expenses"
    ON public.expenses FOR SELECT TO authenticated
    USING (public.is_store_member(user_id));

DROP POLICY IF EXISTS "Users can insert their own expenses" ON public.expenses;
CREATE POLICY "Owners can insert expenses"
    ON public.expenses FOR INSERT TO authenticated
    WITH CHECK (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can update their own expenses" ON public.expenses;
CREATE POLICY "Owners can update expenses"
    ON public.expenses FOR UPDATE TO authenticated
    USING (public.is_store_owner(user_id))
    WITH CHECK (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can delete their own expenses" ON public.expenses;
CREATE POLICY "Owners can delete expenses"
    ON public.expenses FOR DELETE TO authenticated
    USING (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can view their own digital sales"
    ON public.digital_sales;
CREATE POLICY "Store members can view digital sales"
    ON public.digital_sales FOR SELECT TO authenticated
    USING (public.is_store_member(user_id));

DROP POLICY IF EXISTS "Users can insert their own digital sales"
    ON public.digital_sales;
CREATE POLICY "Store members can insert digital sales"
    ON public.digital_sales FOR INSERT TO authenticated
    WITH CHECK (public.is_store_member(user_id));

DROP POLICY IF EXISTS "Users can update their own digital sales"
    ON public.digital_sales;
CREATE POLICY "Owners can update digital sales"
    ON public.digital_sales FOR UPDATE TO authenticated
    USING (public.is_store_owner(user_id))
    WITH CHECK (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can view their own suppliers"
    ON public.suppliers;
CREATE POLICY "Store members can view suppliers"
    ON public.suppliers FOR SELECT TO authenticated
    USING (public.is_store_member(user_id));

DROP POLICY IF EXISTS "Users can insert their own suppliers"
    ON public.suppliers;
CREATE POLICY "Owners can insert suppliers"
    ON public.suppliers FOR INSERT TO authenticated
    WITH CHECK (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can update their own suppliers"
    ON public.suppliers;
CREATE POLICY "Owners can update suppliers"
    ON public.suppliers FOR UPDATE TO authenticated
    USING (public.is_store_owner(user_id))
    WITH CHECK (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can view their own stock movements"
    ON public.stock_movements;
CREATE POLICY "Store members can view stock movements"
    ON public.stock_movements FOR SELECT TO authenticated
    USING (public.is_store_member(user_id));

DROP POLICY IF EXISTS "Users can view their own cash closures"
    ON public.cash_closures;
CREATE POLICY "Store members can view cash closures"
    ON public.cash_closures FOR SELECT TO authenticated
    USING (public.is_store_member(user_id));

DROP POLICY IF EXISTS "Users can insert their own cash closures"
    ON public.cash_closures;
CREATE POLICY "Owners can insert cash closures"
    ON public.cash_closures FOR INSERT TO authenticated
    WITH CHECK (public.is_store_owner(user_id));

DROP POLICY IF EXISTS "Users can update their own cash closures"
    ON public.cash_closures;
CREATE POLICY "Owners can update cash closures"
    ON public.cash_closures FOR UPDATE TO authenticated
    USING (public.is_store_owner(user_id))
    WITH CHECK (public.is_store_owner(user_id));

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
    v_owner_id UUID := public.current_store_owner_id();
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
    IF v_owner_id IS NULL THEN
        RAISE EXCEPTION 'Pengguna belum terautentikasi';
    END IF;

    INSERT INTO public.transactions (
        user_id,
        total_amount,
        total_profit,
        payment_amount,
        change_amount
    ) VALUES (
        v_owner_id,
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
          AND user_id = v_owner_id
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
            v_owner_id,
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
    v_owner_id UUID := public.current_store_owner_id();
    v_transaction RECORD;
    v_item RECORD;
    v_product RECORD;
    v_debt RECORD;
BEGIN
    IF v_owner_id IS NULL THEN
        RAISE EXCEPTION 'Pengguna belum terautentikasi';
    END IF;
    IF NOT public.is_store_owner(v_owner_id) THEN
        RAISE EXCEPTION 'Hanya pemilik yang dapat membatalkan transaksi';
    END IF;
    IF length(trim(p_reason)) = 0 THEN
        RAISE EXCEPTION 'Alasan pembatalan wajib diisi';
    END IF;

    SELECT * INTO v_transaction
    FROM public.transactions
    WHERE id = p_transaction_id
      AND user_id = v_owner_id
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
      AND user_id = v_owner_id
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
          AND user_id = v_owner_id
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
            v_owner_id,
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
