-- ============================================================================
-- RoadGH (roadgh.com) — Supabase Database Schema & RLS Policies
-- Paste this entire script into: Supabase Dashboard -> SQL Editor -> New Query
-- ============================================================================

-- 1. Extensions
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 2. Custom Enums
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'vehicle_category') THEN
    CREATE TYPE public.vehicle_category AS ENUM ('SUV', 'Saloon Car', 'Pickup Truck');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'trip_scope_type') THEN
    CREATE TYPE public.trip_scope_type AS ENUM ('local', 'outside_city');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'driver_option_type') THEN
    CREATE TYPE public.driver_option_type AS ENUM ('self_drive', 'with_driver');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'handover_option_type') THEN
    CREATE TYPE public.handover_option_type AS ENUM ('public_hub', 'map_pin');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'payment_method_type') THEN
    CREATE TYPE public.payment_method_type AS ENUM ('cash', 'mtn_momo');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'booking_status_type') THEN
    CREATE TYPE public.booking_status_type AS ENUM (
      'pending_owner_approval',
      'confirmed',
      'completed',
      'cancelled'
    );
  END IF;
END $$;

-- 3. Profiles Table (synced with auth.users)
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name TEXT NOT NULL,
  phone TEXT,
  city TEXT DEFAULT 'Accra',
  avatar_initials TEXT,
  ghana_card_verified BOOLEAN NOT NULL DEFAULT FALSE,
  ghana_card_doc_path TEXT, -- Path inside private bucket 'verification-docs'
  dvla_doc_path TEXT,       -- Path inside private bucket 'verification-docs'
  is_admin BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Auto-create a profile row when a new user signs up via Supabase Auth
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER SET search_path = public
AS $$
DECLARE
  v_name TEXT;
  v_initials TEXT;
BEGIN
  v_name := COALESCE(NEW.raw_user_meta_data->>'full_name', split_part(NEW.email, '@', 1), 'RoadGH User');
  v_initials := UPPER(LEFT(v_name, 1) || COALESCE(LEFT(split_part(v_name, ' ', 2), 1), ''));
  INSERT INTO public.profiles (id, full_name, phone, avatar_initials)
  VALUES (NEW.id, v_name, NEW.raw_user_meta_data->>'phone', NULLIF(v_initials, ''))
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- 4. Cars Table (Strict 2015+ & Working AC, 100% Owner-Set Pricing)
CREATE TABLE IF NOT EXISTS public.cars (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  category public.vehicle_category NOT NULL,
  year INTEGER NOT NULL CHECK (year >= 2015 AND year <= EXTRACT(YEAR FROM NOW())::INTEGER + 1),
  make TEXT NOT NULL,
  model TEXT NOT NULL,
  color TEXT NOT NULL,
  plate_number TEXT NOT NULL UNIQUE,
  city TEXT NOT NULL DEFAULT 'Accra',
  neighborhood TEXT,
  transmission TEXT NOT NULL DEFAULT 'Automatic',
  seats INTEGER NOT NULL DEFAULT 5 CHECK (seats >= 2 AND seats <= 9),
  has_working_ac BOOLEAN NOT NULL DEFAULT TRUE CHECK (has_working_ac = TRUE),
  self_drive_allowed BOOLEAN NOT NULL DEFAULT TRUE,

  -- 4 Custom Owner-Set Daily Rates in Ghana Cedis (GH₵) — zero platform markup
  rate_local_self_drive NUMERIC(10, 2) CHECK (rate_local_self_drive IS NULL OR rate_local_self_drive > 0),
  rate_local_with_driver NUMERIC(10, 2) NOT NULL CHECK (rate_local_with_driver > 0),
  rate_outside_self_drive NUMERIC(10, 2) CHECK (rate_outside_self_drive IS NULL OR rate_outside_self_drive > 0),
  rate_outside_with_driver NUMERIC(10, 2) NOT NULL CHECK (rate_outside_with_driver > 0),

  photo_url TEXT,
  notes TEXT,
  is_available BOOLEAN NOT NULL DEFAULT TRUE,
  is_verified BOOLEAN NOT NULL DEFAULT FALSE, -- Default false for manual admin review
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

  CONSTRAINT self_drive_requires_rates CHECK (
    (self_drive_allowed = FALSE) OR
    (rate_local_self_drive IS NOT NULL AND rate_outside_self_drive IS NOT NULL)
  )
);

CREATE INDEX IF NOT EXISTS idx_cars_verified_category ON public.cars(is_verified, category);
CREATE INDEX IF NOT EXISTS idx_cars_owner_id ON public.cars(owner_id);

-- 5. Bookings Table
CREATE TABLE IF NOT EXISTS public.bookings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  car_id UUID NOT NULL REFERENCES public.cars(id) ON DELETE RESTRICT,
  renter_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  renter_name TEXT NOT NULL,
  renter_phone TEXT NOT NULL,
  renter_email TEXT,

  trip_scope public.trip_scope_type NOT NULL,
  driver_option public.driver_option_type NOT NULL,
  start_date DATE NOT NULL,
  end_date DATE NOT NULL,
  total_days INTEGER NOT NULL CHECK (total_days >= 1),
  daily_rate_applied NUMERIC(10, 2) NOT NULL CHECK (daily_rate_applied > 0),
  total_amount_ghs NUMERIC(10, 2) NOT NULL CHECK (total_amount_ghs > 0),

  handover_type public.handover_option_type NOT NULL,
  hub_name TEXT,
  ghanapost_gps TEXT,
  map_lat NUMERIC(9, 6),
  map_lng NUMERIC(9, 6),

  payment_method public.payment_method_type NOT NULL,
  payment_status TEXT NOT NULL DEFAULT 'pay_on_handover', -- Ready for Paystack/Hubtel escrow later
  status public.booking_status_type NOT NULL DEFAULT 'pending_owner_approval',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

  CONSTRAINT valid_date_range CHECK (end_date >= start_date)
);

CREATE INDEX IF NOT EXISTS idx_bookings_renter_id ON public.bookings(renter_id);
CREATE INDEX IF NOT EXISTS idx_bookings_car_id ON public.bookings(car_id);

-- 6. Phase 2 Fuel Sharing Waitlist Table
CREATE TABLE IF NOT EXISTS public.fuel_share_waitlist (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email TEXT,
  phone TEXT,
  route_interest TEXT NOT NULL,
  role_preference TEXT NOT NULL DEFAULT 'passenger', -- 'passenger', 'driver', or 'both'
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

  CONSTRAINT waitlist_contact_required CHECK (
    NULLIF(TRIM(COALESCE(email, '')), '') IS NOT NULL OR
    NULLIF(TRIM(COALESCE(phone, '')), '') IS NOT NULL
  )
);

-- 7. Updated-At Trigger Helper
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_profiles_updated ON public.profiles;
CREATE TRIGGER trg_profiles_updated BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS trg_cars_updated ON public.cars;
CREATE TRIGGER trg_cars_updated BEFORE UPDATE ON public.cars
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS trg_bookings_updated ON public.bookings;
CREATE TRIGGER trg_bookings_updated BEFORE UPDATE ON public.bookings
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- 8. Row Level Security (RLS) Policies
-- ============================================================================

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cars ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bookings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fuel_share_waitlist ENABLE ROW LEVEL SECURITY;

-- Profiles: public can view basic verified owner display info; users edit own row
CREATE POLICY "Public can view verified profiles"
  ON public.profiles FOR SELECT
  USING (ghana_card_verified = TRUE OR auth.uid() = id);

CREATE POLICY "Users can insert own profile"
  ON public.profiles FOR INSERT
  WITH CHECK (auth.uid() = id);

CREATE POLICY "Users can update own profile"
  ON public.profiles FOR UPDATE
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- Cars: public reads ONLY verified & available listings; owners manage their own
CREATE POLICY "Public can read verified cars"
  ON public.cars FOR SELECT
  USING (is_verified = TRUE OR auth.uid() = owner_id);

CREATE POLICY "Authenticated users can list own cars"
  ON public.cars FOR INSERT
  WITH CHECK (auth.uid() = owner_id AND is_verified = FALSE);

CREATE POLICY "Owners can update own cars"
  ON public.cars FOR UPDATE
  USING (auth.uid() = owner_id)
  WITH CHECK (auth.uid() = owner_id);

CREATE POLICY "Owners can delete own cars"
  ON public.cars FOR DELETE
  USING (auth.uid() = owner_id);

-- Bookings: renters read/create own; car owners read/update bookings on their cars
CREATE POLICY "Renters and car owners can view bookings"
  ON public.bookings FOR SELECT
  USING (
    auth.uid() = renter_id OR
    EXISTS (
      SELECT 1 FROM public.cars c
      WHERE c.id = bookings.car_id AND c.owner_id = auth.uid()
    )
  );

CREATE POLICY "Authenticated users or renters can create bookings"
  ON public.bookings FOR INSERT
  WITH CHECK (auth.uid() = renter_id OR renter_id IS NULL);

CREATE POLICY "Car owners or renters can update booking status"
  ON public.bookings FOR UPDATE
  USING (
    auth.uid() = renter_id OR
    EXISTS (
      SELECT 1 FROM public.cars c
      WHERE c.id = bookings.car_id AND c.owner_id = auth.uid()
    )
  );

-- Waitlist: anyone can submit; only admins/SQL Editor can read rows (keeps emails/phones private)
CREATE POLICY "Anyone can join fuel sharing waitlist"
  ON public.fuel_share_waitlist FOR INSERT
  WITH CHECK (TRUE);

-- ============================================================================
-- 9. Storage Bucket Setup Guide (run in Supabase Dashboard -> Storage)
-- ============================================================================
-- Create two buckets:
--   1. `car-photos`        -> PUBLIC  (for vehicle exterior/interior photos)
--   2. `verification-docs` -> PRIVATE (for Ghana Card & DVLA roadworthy photos)
--
-- Recommended Storage RLS policies (paste in SQL Editor AFTER creating buckets):
--
--   -- Allow anyone to view car photos
--   CREATE POLICY "Public read car photos"
--     ON storage.objects FOR SELECT
--     USING (bucket_id = 'car-photos');
--
--   -- Allow authenticated owners to upload car photos into their own folder
--   CREATE POLICY "Owners upload own car photos"
--     ON storage.objects FOR INSERT
--     WITH CHECK (
--       bucket_id = 'car-photos' AND
--       auth.role() = 'authenticated' AND
--       (storage.foldername(name))[1] = auth.uid()::text
--     );
--
--   -- Allow authenticated owners to upload Ghana Card / DVLA docs to PRIVATE bucket
--   CREATE POLICY "Owners upload private verification docs"
--     ON storage.objects FOR INSERT
--     WITH CHECK (
--       bucket_id = 'verification-docs' AND
--       auth.role() = 'authenticated' AND
--       (storage.foldername(name))[1] = auth.uid()::text
--     );
--
--   -- Only the owner (or admin via Supabase Dashboard) can read their private docs
--   CREATE POLICY "Owners read own verification docs"
--     ON storage.objects FOR SELECT
--     USING (
--       bucket_id = 'verification-docs' AND
--       (storage.foldername(name))[1] = auth.uid()::text
--     );
--
-- Manual Admin Approval Tip:
--   After reviewing a user's Ghana Card & DVLA doc in the Supabase Dashboard,
--   run:
--     UPDATE public.profiles SET ghana_card_verified = TRUE WHERE id = '<USER_UUID>';
--     UPDATE public.cars SET is_verified = TRUE WHERE owner_id = '<USER_UUID>' AND plate_number = '<PLATE>';
