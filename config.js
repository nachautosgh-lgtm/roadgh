/**
 * RoadGH (roadgh.com) — Public Supabase Configuration
 * ---------------------------------------------------
 * Paste ONLY your public Project URL and anon (public) key from:
 * Supabase Dashboard -> Project Settings -> API
 *
 * SECURITY RULE:
 * NEVER put your `service_role` secret key in this file or any frontend code.
 * Leave these blank to run RoadGH seamlessly in Demo Mode with sample Ghana cars.
 */
window.ROADGH_CONFIG = {
  SUPABASE_URL:"https://epcdihnliowfombvimns.supabase.co",
  SUPABASE_ANON_KEY:"eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImVwY2RpaG5saW93Zm9tYnZpbW5zIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTgwNTI0MTUsImV4cCI6MjExMzYyODQxNX0.Fwo9uutH5v_LRMQu0SYO2Ji7AVmGrlBqJq0qM61lJSE",
  STORAGE_CAR_PHOTOS_BUCKET: "car-photos",
  STORAGE_VERIFICATION_DOCS_BUCKET: "verification-docs",
  APP_NAME: "RoadGH",
  APP_DOMAIN: "roadgh.com",
  LAUNCH_PROMO_LABEL: "Free for the first 6 months • GH₵ 0 to register — Set your own price."
};
