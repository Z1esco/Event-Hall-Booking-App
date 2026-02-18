// ============================================================================
// Stripe API Configuration
// ============================================================================
//
// SECURITY NOTES:
// - The publishable key is safe to include in client-side code
// - The SECRET KEY must NEVER be in client-side code
// - Payment intents must be created server-side (e.g., Firebase Cloud Function)
// - Use TEST keys (pk_test_...) during development
// - Use LIVE keys (pk_live_...) only for production
//
// How to get your Stripe API keys:
// 1. Go to https://dashboard.stripe.com/
// 2. Sign in to your Stripe account (or create one)
// 3. Navigate to Developers > API keys
// 4. Copy your "Publishable key"
//
// ============================================================================

// TODO: Replace with your actual Stripe Publishable Key
// Example: "pk_test_51O2ZrB2eZvKYlo2C..."
const String stripePublishableKey = "pk_test_YOUR_ACTUAL_PUBLISHABLE_KEY";

// REMOVED: Stripe secret key was previously stored here.
// The secret key must ONLY exist on the server side (e.g., Firebase Cloud
// Functions or a backend API). Never embed it in a mobile/web client.
//
// To process payments securely:
// 1. Create a Firebase Cloud Function or backend endpoint
// 2. Move the secret key to that server's environment variables
// 3. Have the client call that endpoint to create PaymentIntents
// 4. Use the returned client_secret with Stripe SDK on the client
