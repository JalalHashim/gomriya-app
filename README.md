# Gomriya — قُمرية

Arabic-first commerce app built with **Flutter** and **Supabase**, designed for customers in Sudan: browse products, manage an account, apply coupons, pay by Bankak, upload the payment notice, and track the order stage by stage.

> 🔒 This repository is private while the product is in testing.

## Features
- Email registration & confirmation (Supabase Auth), customer profile with orders, addresses, sizes, favourites and points
- Product page with size selection, cart with working coupons and a clear final total in SDG
- Bankak payment flow: notice image upload to private storage, order created as *pending verification*
- Admin dashboard: review payment notices with customer/order details, approve or reject, order status updates
- Order tracking timeline, Arabic RTL throughout, custom visual identity and typography
- Full in-app policies (terms, privacy, refunds, shipping)

## Tech Stack
Flutter · Dart · Supabase (Postgres + Row Level Security, Auth, Storage) · GitHub Actions (iOS IPA build)

## Screenshots
| Splash | Home | Product | Cart |
|---|---|---|---|
| ![Splash](docs/screenshots/00-splash.png) | ![Home](docs/screenshots/01-home.png) | ![Product](docs/screenshots/02-product.png) | ![Cart](docs/screenshots/03-cart.png) |

## Notes
- The Supabase anon/publishable key in the app config is a public client key; all data access is enforced by Row Level Security policies.
- Never commit the `service_role` key or database password.
