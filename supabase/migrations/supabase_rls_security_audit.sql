-- ==============================================================================
-- TAHAP 1: AUDIT & AKTIVASI KEAMANAN MULTI-WARUNG (SUPABASE RLS)
-- WarungKu v1 — Isolasi Data Antar-Akun
-- Jalankan seluruh script ini di SQL Editor pada Dashboard Supabase Anda.
-- ==============================================================================

-- 1. Pastikan default user_id otomatis terisi auth.uid() pada tabel yang di-insert langsung dari Flutter
ALTER TABLE public.products
    ALTER COLUMN user_id SET DEFAULT auth.uid();

ALTER TABLE public.transactions
    ALTER COLUMN user_id SET DEFAULT auth.uid();

ALTER TABLE public.customers
    ALTER COLUMN user_id SET DEFAULT auth.uid();

ALTER TABLE public.customer_debts
    ALTER COLUMN user_id SET DEFAULT auth.uid();

ALTER TABLE public.debt_payments
    ALTER COLUMN user_id SET DEFAULT auth.uid();

ALTER TABLE public.expenses
    ALTER COLUMN user_id SET DEFAULT auth.uid();

-- 2. Aktifkan Row Level Security (RLS) pada SELURUH 7 tabel
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transaction_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer_debts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.debt_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;

-- ==============================================================================
-- 3. Policy RLS: PRODUCTS
-- ==============================================================================
DROP POLICY IF EXISTS "Users can view their own products" ON public.products;
CREATE POLICY "Users can view their own products"
    ON public.products FOR SELECT
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own products" ON public.products;
CREATE POLICY "Users can insert their own products"
    ON public.products FOR INSERT
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own products" ON public.products;
CREATE POLICY "Users can update their own products"
    ON public.products FOR UPDATE
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own products" ON public.products;
CREATE POLICY "Users can delete their own products"
    ON public.products FOR DELETE
    USING (auth.uid() = user_id);

-- ==============================================================================
-- 4. Policy RLS: TRANSACTIONS
-- ==============================================================================
DROP POLICY IF EXISTS "Users can view their own transactions" ON public.transactions;
CREATE POLICY "Users can view their own transactions"
    ON public.transactions FOR SELECT
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own transactions" ON public.transactions;
CREATE POLICY "Users can insert their own transactions"
    ON public.transactions FOR INSERT
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own transactions" ON public.transactions;
CREATE POLICY "Users can update their own transactions"
    ON public.transactions FOR UPDATE
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own transactions" ON public.transactions;
CREATE POLICY "Users can delete their own transactions"
    ON public.transactions FOR DELETE
    USING (auth.uid() = user_id);

-- ==============================================================================
-- 5. Policy RLS: TRANSACTION_ITEMS (tervalidasi via relasi induk transactions)
-- ==============================================================================
DROP POLICY IF EXISTS "Users can view their own transaction items" ON public.transaction_items;
CREATE POLICY "Users can view their own transaction items"
    ON public.transaction_items FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM public.transactions t
            WHERE t.id = transaction_items.transaction_id
              AND t.user_id = auth.uid()
        )
    );

DROP POLICY IF EXISTS "Users can insert their own transaction items" ON public.transaction_items;
CREATE POLICY "Users can insert their own transaction items"
    ON public.transaction_items FOR INSERT
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.transactions t
            WHERE t.id = transaction_items.transaction_id
              AND t.user_id = auth.uid()
        )
    );

DROP POLICY IF EXISTS "Users can update their own transaction items" ON public.transaction_items;
CREATE POLICY "Users can update their own transaction items"
    ON public.transaction_items FOR UPDATE
    USING (
        EXISTS (
            SELECT 1 FROM public.transactions t
            WHERE t.id = transaction_items.transaction_id
              AND t.user_id = auth.uid()
        )
    )
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.transactions t
            WHERE t.id = transaction_items.transaction_id
              AND t.user_id = auth.uid()
        )
    );

DROP POLICY IF EXISTS "Users can delete their own transaction items" ON public.transaction_items;
CREATE POLICY "Users can delete their own transaction items"
    ON public.transaction_items FOR DELETE
    USING (
        EXISTS (
            SELECT 1 FROM public.transactions t
            WHERE t.id = transaction_items.transaction_id
              AND t.user_id = auth.uid()
        )
    );

-- ==============================================================================
-- 6. Policy RLS: CUSTOMERS
-- ==============================================================================
DROP POLICY IF EXISTS "Users can view their own customers" ON public.customers;
CREATE POLICY "Users can view their own customers"
    ON public.customers FOR SELECT
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own customers" ON public.customers;
CREATE POLICY "Users can insert their own customers"
    ON public.customers FOR INSERT
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own customers" ON public.customers;
CREATE POLICY "Users can update their own customers"
    ON public.customers FOR UPDATE
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own customers" ON public.customers;
CREATE POLICY "Users can delete their own customers"
    ON public.customers FOR DELETE
    USING (auth.uid() = user_id);

-- ==============================================================================
-- 7. Policy RLS: CUSTOMER_DEBTS
-- ==============================================================================
DROP POLICY IF EXISTS "Users can view their own debts" ON public.customer_debts;
CREATE POLICY "Users can view their own debts"
    ON public.customer_debts FOR SELECT
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own debts" ON public.customer_debts;
CREATE POLICY "Users can insert their own debts"
    ON public.customer_debts FOR INSERT
    WITH CHECK (
        auth.uid() = user_id
        AND EXISTS (
            SELECT 1 FROM public.customers c
            WHERE c.id = customer_debts.customer_id
              AND c.user_id = auth.uid()
        )
    );

DROP POLICY IF EXISTS "Users can update their own debts" ON public.customer_debts;
CREATE POLICY "Users can update their own debts"
    ON public.customer_debts FOR UPDATE
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own debts" ON public.customer_debts;
CREATE POLICY "Users can delete their own debts"
    ON public.customer_debts FOR DELETE
    USING (auth.uid() = user_id);

-- ==============================================================================
-- 8. Policy RLS: DEBT_PAYMENTS (tervalidasi via user_id & relasi induk customer_debts)
-- ==============================================================================
DROP POLICY IF EXISTS "Users can view their own debt payments" ON public.debt_payments;
CREATE POLICY "Users can view their own debt payments"
    ON public.debt_payments FOR SELECT
    USING (
        auth.uid() = user_id
        AND EXISTS (
            SELECT 1 FROM public.customer_debts d
            WHERE d.id = debt_payments.debt_id
              AND d.user_id = auth.uid()
        )
    );

DROP POLICY IF EXISTS "Users can insert their own debt payments" ON public.debt_payments;
CREATE POLICY "Users can insert their own debt payments"
    ON public.debt_payments FOR INSERT
    WITH CHECK (
        auth.uid() = user_id
        AND EXISTS (
            SELECT 1 FROM public.customer_debts d
            WHERE d.id = debt_payments.debt_id
              AND d.user_id = auth.uid()
        )
    );

DROP POLICY IF EXISTS "Users can update their own debt payments" ON public.debt_payments;
CREATE POLICY "Users can update their own debt payments"
    ON public.debt_payments FOR UPDATE
    USING (
        auth.uid() = user_id
        AND EXISTS (
            SELECT 1 FROM public.customer_debts d
            WHERE d.id = debt_payments.debt_id
              AND d.user_id = auth.uid()
        )
    )
    WITH CHECK (
        auth.uid() = user_id
        AND EXISTS (
            SELECT 1 FROM public.customer_debts d
            WHERE d.id = debt_payments.debt_id
              AND d.user_id = auth.uid()
        )
    );

DROP POLICY IF EXISTS "Users can delete their own debt payments" ON public.debt_payments;
CREATE POLICY "Users can delete their own debt payments"
    ON public.debt_payments FOR DELETE
    USING (
        auth.uid() = user_id
        AND EXISTS (
            SELECT 1 FROM public.customer_debts d
            WHERE d.id = debt_payments.debt_id
              AND d.user_id = auth.uid()
        )
    );

-- ==============================================================================
-- 9. Policy RLS: EXPENSES
-- ==============================================================================
DROP POLICY IF EXISTS "Users can view their own expenses" ON public.expenses;
CREATE POLICY "Users can view their own expenses"
    ON public.expenses FOR SELECT
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own expenses" ON public.expenses;
CREATE POLICY "Users can insert their own expenses"
    ON public.expenses FOR INSERT
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own expenses" ON public.expenses;
CREATE POLICY "Users can update their own expenses"
    ON public.expenses FOR UPDATE
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own expenses" ON public.expenses;
CREATE POLICY "Users can delete their own expenses"
    ON public.expenses FOR DELETE
    USING (auth.uid() = user_id);

-- ==============================================================================
-- 10. Query Verifikasi Status RLS (pastikan rowsecurity = true untuk semua 7 tabel)
-- ==============================================================================
SELECT tablename, rowsecurity
FROM pg_tables
WHERE schemaname = 'public'
  AND tablename IN (
      'products',
      'transactions',
      'transaction_items',
      'customers',
      'customer_debts',
      'debt_payments',
      'expenses'
  )
ORDER BY tablename;
