CREATE TABLE IF NOT EXISTS public.suppliers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL DEFAULT auth.uid()
        REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL CHECK (length(trim(name)) > 0),
    category TEXT NOT NULL DEFAULT 'Umum',
    whatsapp_number TEXT,
    lead_time_days INTEGER CHECK (lead_time_days IS NULL OR lead_time_days >= 0),
    notes TEXT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.suppliers
    ADD COLUMN IF NOT EXISTS id UUID DEFAULT gen_random_uuid(),
    ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
    ADD COLUMN IF NOT EXISTS name TEXT,
    ADD COLUMN IF NOT EXISTS category TEXT DEFAULT 'Umum',
    ADD COLUMN IF NOT EXISTS whatsapp_number TEXT,
    ADD COLUMN IF NOT EXISTS lead_time_days INTEGER,
    ADD COLUMN IF NOT EXISTS notes TEXT,
    ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();

ALTER TABLE public.suppliers
    ALTER COLUMN user_id SET DEFAULT auth.uid(),
    ALTER COLUMN category SET DEFAULT 'Umum',
    ALTER COLUMN is_active SET DEFAULT TRUE;

UPDATE public.suppliers
SET category = 'Umum'
WHERE category IS NULL OR length(trim(category)) = 0;

UPDATE public.suppliers
SET is_active = TRUE
WHERE is_active IS NULL;

ALTER TABLE public.suppliers
    ALTER COLUMN category SET NOT NULL,
    ALTER COLUMN is_active SET NOT NULL;

CREATE INDEX IF NOT EXISTS idx_suppliers_user_active_name
    ON public.suppliers (user_id, is_active, name);

ALTER TABLE public.suppliers ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Suppliers are isolated by owner"
    ON public.suppliers;
CREATE POLICY "Suppliers are isolated by owner"
    ON public.suppliers AS RESTRICTIVE FOR ALL
    TO public
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can view their own suppliers"
    ON public.suppliers;
CREATE POLICY "Users can view their own suppliers"
    ON public.suppliers FOR SELECT
    TO authenticated
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own suppliers"
    ON public.suppliers;
CREATE POLICY "Users can insert their own suppliers"
    ON public.suppliers FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own suppliers"
    ON public.suppliers;
CREATE POLICY "Users can update their own suppliers"
    ON public.suppliers FOR UPDATE
    TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

GRANT SELECT, INSERT, UPDATE ON public.suppliers TO authenticated;
