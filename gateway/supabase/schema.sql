-- AtelierAI Gateway Database Schema
-- Run in Supabase SQL Editor

-- Enable UUID extension
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Users table (extends Supabase auth.users)
CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID REFERENCES auth.users(id) ON DELETE CASCADE PRIMARY KEY,
    email TEXT UNIQUE NOT NULL,
    full_name TEXT,
    avatar_url TEXT,
    subscription_tier TEXT DEFAULT 'free',
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- User credits for AI generation
CREATE TABLE IF NOT EXISTS public.user_credits (
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE PRIMARY KEY,
    balance INTEGER DEFAULT 0,
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Credit transactions for audit trail
CREATE TABLE IF NOT EXISTS public.credit_transactions (
    id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
    job_id UUID,
    transaction_id TEXT,
    amount INTEGER NOT NULL,
    type TEXT NOT NULL CHECK (type IN ('generation', 'purchase', 'refund', 'bonus')),
    description TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Generation jobs
CREATE TABLE IF NOT EXISTS public.generation_jobs (
    job_id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
    task TEXT NOT NULL CHECK (task IN ('sketch_to_render', 'print_generation', 'recolor', 'model_preview')),
    prompt TEXT NOT NULL,
    image_url TEXT,
    model TEXT DEFAULT 'default',
    status TEXT NOT NULL DEFAULT 'queued' CHECK (status IN ('queued', 'processing', 'completed', 'failed', 'cancelled')),
    result_urls TEXT[] DEFAULT '{}',
    error TEXT,
    webhook_url TEXT,
    parameters JSONB DEFAULT '{}',
    credits_used INTEGER DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    completed_at TIMESTAMPTZ
);

-- Design projects (synced from iOS app)
CREATE TABLE IF NOT EXISTS public.design_projects (
    id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
    name TEXT NOT NULL,
    description TEXT,
    canvas_width INTEGER DEFAULT 2048,
    canvas_height INTEGER DEFAULT 2048,
    thumbnail_url TEXT,
    is_public BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Design layers (for project persistence)
CREATE TABLE IF NOT EXISTS public.design_layers (
    id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    project_id UUID REFERENCES public.design_projects(id) ON DELETE CASCADE NOT NULL,
    name TEXT NOT NULL,
    layer_order INTEGER NOT NULL,
    is_visible BOOLEAN DEFAULT TRUE,
    opacity REAL DEFAULT 1.0,
    drawing_data BYTEA,
    blend_mode TEXT DEFAULT 'normal',
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Fabric swatches library
CREATE TABLE IF NOT EXISTS public.fabric_swatches (
    id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    category TEXT,
    pattern_type TEXT CHECK (pattern_type IN ('solid', 'stripe', 'plaid', 'floral', 'geometric', 'abstract', 'custom')),
    image_url TEXT NOT NULL,
    repeat_x BOOLEAN DEFAULT TRUE,
    repeat_y BOOLEAN DEFAULT TRUE,
    scale REAL DEFAULT 1.0,
    rotation REAL DEFAULT 0.0,
    is_public BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Croquis library (fashion templates)
CREATE TABLE IF NOT EXISTS public.croquis (
    id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    category TEXT,
    gender TEXT CHECK (gender IN ('female', 'male', 'unisex', 'child')),
    body_type TEXT,
    pose_name TEXT,
    model_3d_url TEXT,
    thumbnail_url TEXT,
    is_public BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Indexes
CREATE INDEX IF NOT EXISTS idx_generation_jobs_user_id ON public.generation_jobs(user_id);
CREATE INDEX IF NOT EXISTS idx_generation_jobs_status ON public.generation_jobs(status);
CREATE INDEX IF NOT EXISTS idx_generation_jobs_created_at ON public.generation_jobs(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_design_projects_user_id ON public.design_projects(user_id);
CREATE INDEX IF NOT EXISTS idx_design_layers_project_id ON public.design_layers(project_id);
CREATE INDEX IF NOT EXISTS idx_credit_transactions_user_id ON public.credit_transactions(user_id);

-- Row Level Security
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_credits ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.credit_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.generation_jobs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.design_projects ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.design_layers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fabric_swatches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.croquis ENABLE ROW LEVEL SECURITY;

-- Policies
CREATE POLICY "Users can view own profile" ON public.profiles
    FOR SELECT USING (auth.uid() = id);

CREATE POLICY "Users can update own profile" ON public.profiles
    FOR UPDATE USING (auth.uid() = id);

CREATE POLICY "Users can view own credits" ON public.user_credits
    FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can view own transactions" ON public.credit_transactions
    FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can view own jobs" ON public.generation_jobs
    FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can insert own jobs" ON public.generation_jobs
    FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update own jobs" ON public.generation_jobs
    FOR UPDATE USING (auth.uid() = user_id);

CREATE POLICY "Users can view own projects" ON public.design_projects
    FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can insert own projects" ON public.design_projects
    FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update own projects" ON public.design_projects
    FOR UPDATE USING (auth.uid() = user_id);

CREATE POLICY "Users can delete own projects" ON public.design_projects
    FOR DELETE USING (auth.uid() = user_id);

CREATE POLICY "Users can view own layers" ON public.design_layers
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM public.design_projects
            WHERE id = project_id AND user_id = auth.uid()
        )
    );

CREATE POLICY "Users can manage own layers" ON public.design_layers
    FOR ALL USING (
        EXISTS (
            SELECT 1 FROM public.design_projects
            WHERE id = project_id AND user_id = auth.uid()
        )
    );

CREATE POLICY "Public fabrics visible to all" ON public.fabric_swatches
    FOR SELECT USING (is_public = TRUE OR user_id = auth.uid());

CREATE POLICY "Users can manage own fabrics" ON public.fabric_swatches
    FOR ALL USING (user_id = auth.uid());

CREATE POLICY "Public croquis visible to all" ON public.croquis
    FOR SELECT USING (is_public = TRUE OR user_id = auth.uid());

CREATE POLICY "Users can manage own croquis" ON public.croquis
    FOR ALL USING (user_id = auth.uid());

-- Updated at trigger
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ language 'plpgsql';

CREATE TRIGGER update_profiles_updated_at
    BEFORE UPDATE ON public.profiles
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_user_credits_updated_at
    BEFORE UPDATE ON public.user_credits
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_generation_jobs_updated_at
    BEFORE UPDATE ON public.generation_jobs
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_design_projects_updated_at
    BEFORE UPDATE ON public.design_projects
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_design_layers_updated_at
    BEFORE UPDATE ON public.design_layers
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();