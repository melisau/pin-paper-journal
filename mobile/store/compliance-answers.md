# Play Console forms: answers for Scraply 1.0.0

Answers are based on the code in this repository (mobile/ and the shared web backend). Re-check them if a feature changes.

## App details

| Field | Answer |
|---|---|
| App or game | App |
| Free or paid | Free |
| Category | Lifestyle (alternative: Productivity) |
| Tags | Journal, Diary, Notes |
| Contains ads | No |
| In-app purchases | No |
| Target audience | 18 and over |
| Designed for children / Families policy | No (not designed for children; avoids Families policy requirements) |
| Government, news, health, finance app | No, No, No, No |
| Contact email | Owner's email (to be entered, not in repo) |
| Privacy policy URL | https://scraply.melisauyar.com/privacy (text still draft) |
| Account deletion URL | https://scraply.melisauyar.com/account/delete |

## Content rating (IARC questionnaire)

Category: Utility, productivity, communication or other.

| Question | Answer |
|---|---|
| Violence (realistic or fantasy) | No |
| Sexual content or nudity | No |
| Profanity or crude humor | No |
| Controlled substances | No |
| Gambling or simulated gambling | No |
| User-generated content visible to other users | No (journals are private and never shared with other users) |
| Users can interact or exchange content | No |
| Shares user location | No |
| Digital purchases | No |

Expected result: a low rating, for example PEGI 3 / ESRB Everyone. The IARC result is set by the questionnaire, so the console shows the final rating.

## Data safety

### Data collected

| Data type | Collected | Shared | Optional | Purpose |
|---|---|---|---|---|
| Email address | Yes | No | No (needed for sign-in) | Account management |
| Photos | Yes | No | Yes (only when the user adds a picture) | App functionality |
| Other user-generated content (journal pages, stickers, vision boards) | Yes | No | Yes (user chooses what to write) | App functionality |

Not collected: name, phone number, location, contacts, messages, financial info, health info, device IDs, app activity analytics, crash logs (no SDK in the app), advertising ID.

Basis for the answers: the Android app has no analytics or crash SDK, and the web app has no third-party trackers (see the privacy text). Verify this in the final APK dependency list before submission.

### Data handling

| Question | Answer |
|---|---|
| Data encrypted in transit | Yes (HTTPS / TLS) |
| Data encrypted at rest | Yes. Journal content and photos are encrypted on the device before upload, so the server stores ciphertext. Email and technical metadata are protected by the hosting provider. |
| Users can request data deletion | Yes, in the app and on the web (account deletion removes the account, journals and photos) |
| Committed to Play Families policy | No (not a children's app) |
| Independent security review | No (do not claim one unless a review exists) |

## Permissions in the Android manifest

The manifest currently declares only INTERNET. Photos are picked through the system picker, so the app does not ask for broad media access. If a later build adds a media permission, update the Data safety form and the privacy text.

## App access

No login-only restrictions for reviewers unless Play asks. If reviewers need an account, the owner creates a test account and enters the credentials in the App access section. Do not put real credentials in the repo.

## Ads declaration

No ads. Do not enable the ads SDK declaration.
