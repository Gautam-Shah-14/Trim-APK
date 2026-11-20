# Play Store Data Safety — Trim Customer App

> Fill in the Google Play Console Data Safety form using the information below.

## Data collected

| Data type | Collected | Purpose | Shared with third parties | Optional |
|---|---|---|---|---|
| **Name** | Yes | Account creation, display in profile | No | No (required for account) |
| **Email address** | Yes | Account creation, OTP verification, transactional emails | No | Yes (phone can be used instead) |
| **Phone number** | Yes | Account identification | Shared with salons only when a booking is made | Yes (email can be used instead) |
| **Approximate location** | Yes | Finding nearby salons | No | Yes (user can skip; search works without it) |
| **Photos (camera)** | Yes | Style Studio face shape analysis | No — processed on-device ONLY, never uploaded, never stored on server | Yes |
| **App interactions** (bookings, reviews) | Yes | Core app functionality | Not shared with third parties; booking details shared with the booked salon | No (inherent to the service) |

## Data NOT collected

- Precise location (only approximate/coarse used for salon discovery)
- Financial/payment information (customers pay salons directly; Trim does not process customer payments)
- Contacts, call logs, SMS
- Files and documents
- Health and fitness data
- Web browsing history
- Device or other identifiers for advertising

## Security practices

- **Data encrypted in transit**: Yes (all API communication over HTTPS/TLS)
- **Data encrypted at rest**: Database hosted on Supabase (PostgreSQL with encryption at rest)
- **Data deletion**: Users can delete their account from the app (Profile > Delete my account); profile is anonymised and the user is signed out
- **Data retention**: Anonymised booking records are retained for salon business records; personal data is removed on deletion

## Third-party SDKs and services

- **No third-party analytics SDKs** (no Firebase Analytics, no Google Analytics, no Mixpanel, etc.)
- **No advertising SDKs** (no AdMob, no ad networks)
- **No crash-reporting SDKs** that collect personal data
- **Google ML Kit** (Face Mesh Detection): runs entirely on-device; no data sent to Google servers

## Answers for the Data Safety form

1. **Does your app collect or share any of the required user data types?** Yes
2. **Is all of the user data collected by your app encrypted in transit?** Yes
3. **Do you provide a way for users to request that their data is deleted?** Yes
4. **Are you committed to complying with the Families Policy?** N/A (not a family/children app)

## Links for the form

- Privacy Policy: `https://tokenburners.co.in/legal/privacy-policy`
- Terms of Use: `https://tokenburners.co.in/legal/terms-of-use`
