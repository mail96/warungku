-- ==============================================================================
-- SKEMA BUKU HUTANG / KASBON PELANGGAN (WARUNGKU)
-- Jalankan seluruh query di bawah ini di SQL Editor pada Dashboard Supabase Anda.
-- ==============================================================================

-- 1. Tabel Pelanggan (Customers)
CREATE TABLE IF NOT EXISTS public.customers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE DEFAULT auth.uid(),
    name TEXT NOT NULL,
    phone TEXT,
    address TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_customers_user_id ON public.customers(user_id);
CREATE INDEX IF NOT EXISTS idx_customers_name ON public.customers(name);

-- 2. Tabel Catatan Hutang / Kasbon Pelanggan (Customer Debts)
CREATE TABLE IF NOT EXISTS public.customer_debts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE DEFAULT auth.uid(),
    customer_id UUID NOT NULL REFERENCES public.customers(id) ON DELETE CASCADE,
    transaction_id UUID REFERENCES public.transactions(id) ON DELETE SET NULL,
    description TEXT NOT NULL,
    amount BIGINT NOT NULL CHECK (amount > 0),
    paid_amount BIGINT NOT NULL DEFAULT 0 CHECK (paid_amount >= 0 AND paid_amount <= amount),
    status TEXT NOT NULL DEFAULT 'unpaid' CHECK (status IN ('unpaid', 'partial', 'paid')),
    due_date TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_customer_debts_user_id ON public.customer_debts(user_id);
CREATE INDEX IF NOT EXISTS idx_customer_debts_customer_id ON public.customer_debts(customer_id);
CREATE INDEX IF NOT EXISTS idx_customer_debts_status ON public.customer_debts(status);

-- 3. Tabel Riwayat Pembayaran / Cicilan Kasbon (Debt Payments)
CREATE TABLE IF NOT EXISTS public.debt_payments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE DEFAULT auth.uid(),
    debt_id UUID NOT NULL REFERENCES public.customer_debts(id) ON DELETE CASCADE,
    amount BIGINT NOT NULL CHECK (amount > 0),
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_debt_payments_user_id ON public.debt_payments(user_id);
CREATE INDEX IF NOT EXISTS idx_debt_payments_debt_id ON public.debt_payments(debt_id);

-- 4. Enable Row Level Security (RLS)
ALTER TABLE public.customers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer_debts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.debt_payments ENABLE ROW LEVEL SECURITY;

-- Policy RLS untuk Customers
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

-- Policy RLS untuk Customer Debts
DROP POLICY IF EXISTS "Users can view their own debts" ON public.customer_debts;
CREATE POLICY "Users can view their own debts" 
    ON public.customer_debts FOR SELECT 
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own debts" ON public.customer_debts;
CREATE POLICY "Users can insert their own debts" 
    ON public.customer_debts FOR INSERT 
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own debts" ON public.customer_debts;
CREATE POLICY "Users can update their own debts" 
    ON public.customer_debts FOR UPDATE 
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own debts" ON public.customer_debts;
CREATE POLICY "Users can delete their own debts" 
    ON public.customer_debts FOR DELETE 
    USING (auth.uid() = user_id);

-- Policy RLS untuk Debt Payments
DROP POLICY IF EXISTS "Users can view their own debt payments" ON public.debt_payments;
CREATE POLICY "Users can view their own debt payments" 
    ON public.debt_payments FOR SELECT 
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own debt payments" ON public.debt_payments;
CREATE POLICY "Users can insert their own debt payments" 
    ON public.debt_payments FOR INSERT 
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own debt payments" ON public.debt_payments;
CREATE POLICY "Users can delete their own debt payments" 
    ON public.debt_payments FOR DELETE 
    USING (auth.uid() = user_id);
