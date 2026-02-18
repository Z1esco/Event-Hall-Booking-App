// ============================================================================
// Stripe API Configuration
// ============================================================================
//
// CRITICAL: Before deploying or testing payments, you MUST replace the
// placeholder values below with your actual Stripe API keys.
//
// How to get your Stripe API keys:
// 1. Go to https://dashboard.stripe.com/
// 2. Sign in to your Stripe account (or create one)
// 3. Navigate to Developers > API keys
// 4. Copy your "Publishable key" and "Secret key"
//
// SECURITY WARNINGS:
// - NEVER commit real secret keys to version control (use environment variables)
// - Use TEST keys (pk_test_... and sk_test_...) during development
// - Use LIVE keys (pk_live_... and sk_live_...) only for production
// - Keep your Secret key private - it should only be used server-side
//
// ============================================================================

// TODO: Replace with your actual Stripe Publishable Key
// Example: "pk_test_51O2ZrB2eZvKYlo2C..."
String publishedkey = "pk_test_YOUR_ACTUAL_PUBLISHABLE_KEY";

// TODO: Replace with your actual Stripe Secret Key
// Example: "sk_test_51O2ZrB2eZvKYlo2C..."
// WARNING: This should ideally be stored server-side, not in the app
String secretkey = "sk_test_YOUR_ACTUAL_SECRET_KEY";