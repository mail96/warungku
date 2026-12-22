CREATE TABLE IF NOT EXISTS public.digital_sales (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL DEFAULT auth.uid()
        REFERENCES auth.users(id) ON DELETE CASCADE,
    category TEXT NOT NULL CHECK (length(trim(category)) > 0),
    description TEXT NOT NULL CHECK (length(trim(description)) > 0),
    provider TEXT,
    customer_reference TEXT,
    provider_reference TEXT,
    cost_amount BIGINT NOT NULL CHECK (cost_amount >= 0),
    sell_amount BIGINT NOT NULL CHECK (sell_amount > 0),
    payment_method TEXT NOT NULL
        CHECK (payment_method IN ('cash', 'qris', 'transfer', 'other')),
    status TEXT NOT NULL DEFAULT 'success'
        CHECK (status IN ('pending', 'success', 'failed')),
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    completed_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    CHECK (
        (status = 'success' AND completed_at IS NOT NULL)
        OR (status <> 'success' AND completed_at IS NULL)
    )
);

CREATE INDEX IF NOT EXISTS idx_digital_sales_user_created_at
    ON public.digital_sales (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_digital_sales_user_completed_at
    ON public.digital_sales (user_id, completed_at DESC)
    WHERE status = 'success';

ALTER TABLE public.digital_sales ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own digital sales"
    ON public.digital_sales;
CREATE POLICY "Users can view their own digital sales"
    ON public.digital_sales FOR SELECT
    TO authenticated
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own digital sales"
    ON public.digital_sales;
CREATE POLICY "Users can insert their own digital sales"
    ON public.digital_sales FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own digital sales"
    ON public.digital_sales;
CREATE POLICY "Users can update their own digital sales"
    ON public.digital_sales FOR UPDATE
    TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

GRANT SELECT, INSERT, UPDATE ON public.digital_sales TO authenticated;
