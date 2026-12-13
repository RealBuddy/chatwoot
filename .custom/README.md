# Fork patches

Branch `custom/main` = upstream release tag in `.custom/BASE_TAG` + the commits below.
The server image is built from this branch by `.github/workflows/custom-build.yml`
and published as `ghcr.io/<owner>/chatwoot:<base-tag>-custom`.

## Patches

1. **Email delivery status from Brevo** (backend, additive only)
   - `config/initializers/zz_brevo_email_status_routes.rb` – route `POST /webhooks/brevo/:token`
   - `app/controllers/webhooks/brevo_controller.rb`, `app/jobs/webhooks/brevo_events_job.rb`,
     `app/services/brevo/email_event_service.rb`
   - Needs env `BREVO_WEBHOOK_TOKEN`; Brevo transactional webhook URL is
     `https://<chatwoot-host>/webhooks/brevo/<BREVO_WEBHOOK_TOKEN>`.
   - Matches Brevo `message-id` to the Chatwoot Message-ID
     `conversation/<uuid>/messages/<id>@domain`; sets message status
     (delivered / read / failed) and adds private notes.
2. **Email ticks in the UI** – `MessageMeta.vue` (+8 lines): delivered/read for email inboxes.
3. **Email rendering in an isolated iframe** – `bubbles/Email/EmailFrame.vue` (new) replaces
   vue-letter's `<Letter>` via one import line in `bubbles/Email/Index.vue`; the
   "expand" clamp is disabled there (1 line). Restores `<head>` styles that the quote
   extractor drops.

Upstream files touched: `MessageMeta.vue`, `bubbles/Email/Index.vue`,
`bubbles/Email/specs/Index.spec.js`. Everything else is new files.

## Upgrading

`.github/workflows/custom-upstream-check.yml` runs weekly: if upstream has a newer
release tag it rebases these commits onto it as `custom/<tag>`, runs the build
workflow and opens an issue if the rebase or tests fail. To adopt: fast-forward
`custom/main` to `custom/<tag>` and switch the server image tag.

## Public repository

This fork is public. Never commit secrets, hostnames, IPs, customer or business data.
Configuration comes only from environment variables on the server.
