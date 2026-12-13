# Fork patches

Branch `custom/main` = upstream release tag in `.custom/BASE_TAG` + the commits below.
The server image is built from this branch by `.github/workflows/custom-build.yml`
(manual run only) and published as `ghcr.io/<owner>/chatwoot:<base-tag>-custom`.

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

4. **Email reply quotes without the staircase, no tracking URLs in quotes** –
   `config/initializers/zz_email_quote_style.rb` (new) styles `<blockquote>` Gmail-like and drops
   Brevo/Sendinblue click-tracking URLs (`…/tr/…`) that clients like Gmail spell out in the
   plain-text part the quote is built from; used from
   `app/views/mailers/conversation_reply_mailer/email_reply.html.erb` (2 lines).
5. **Plain-text part for email replies** – `app/views/mailers/conversation_reply_mailer/email_reply.text.erb`
   (new): upstream sends HTML-only replies, which spam filters penalise; with this template
   ActionMailer sends multipart/alternative. Upstream mailer specs adjusted to read `html_part`.
6. **Read status synced to the mailbox** – opening an email conversation flags its incoming emails
   `\Seen` over IMAP (`app/services/imap/mark_seen_service.rb`, `app/jobs/imap/mark_seen_job.rb`,
   hooked via `config/initializers/zz_imap_mark_seen.rb` into
   `Notification::MarkConversationReadService`). Upstream only reads with BODY.PEEK.

Upstream files touched: `MessageMeta.vue`, `bubbles/Email/Index.vue`,
`bubbles/Email/specs/Index.spec.js`, `conversation_reply_mailer/email_reply.html.erb`. Everything else is new files.

## Upgrading

Manual: `git rebase --onto <new-tag> <old-tag> custom/main`, update `.custom/BASE_TAG`,
push, run the build workflow, switch the server image tag.
`.github/workflows/custom-upstream-check.yml` can do the rebase for you (manual run;
its schedule is disabled in the repository settings).

## Public repository

This fork is public. Never commit secrets, hostnames, IPs, customer or business data.
Configuration comes only from environment variables on the server.
