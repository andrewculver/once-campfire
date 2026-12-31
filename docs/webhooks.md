# Webhooks

With a webhook, Campfire tells another site or service what happens in your rooms, by sending it a request for each event.

Everyone has their own. Open your profile, choose **Webhooks**, and add one with a name, the address to send to, and the kinds of event you want.
A webhook only gets what happens in rooms its owner is in, direct messages included.

## Events

| Event | Sent when |
|---|---|
| `message.created` | Someone posts a message |
| `message.updated` | Someone edits what a message says |
| `message.deleted` | A message is deleted |
| `boost.created` | Someone boosts a message |
| `boost.deleted` | A boost is removed |

## Requests

Each event is a `POST` with a JSON body:

```json
{
  "event_id": "1e76034cf80a9455eef8e6bf1490fb6e",
  "event_type": "message.created",
  "subject_id": 123,
  "subject_type": "Message",
  "data": {
    "id": 123,
    "created_at": "2026-12-31T18:16:28.614Z",
    "updated_at": "2026-12-31T18:16:28.616Z",
    "body": { "plain_text": "Hello there", "html": "<div class=\"lexxy-content\">…</div>" },
    "creator": { "id": 2, "name": "Jason", "role": "member" },
    "room": { "id": 2, "name": "Designers" },
    "path": "/rooms/2/@123"
  }
}
```

- A boost's `data` has its `id`, `content`, `created_at`, `booster`, `message` and `room`.
- A deleted message or boost is named by its `id` and `room`. What it said isn't repeated.
- A direct room has no `name`.

Answer with a `2xx` status within 15 seconds. Anything else, a redirect included, counts as a failure.

## Checking the signature

A webhook's signing secret is shown once, when the webhook is added. Every request carries three headers:

| Header | What it holds |
|---|---|
| `X-Webhook-Campfire-Id` | The event's ID, the same on every attempt at delivering it |
| `X-Webhook-Campfire-Timestamp` | When the request was signed, in seconds since 1970 |
| `X-Webhook-Campfire-Signature` | `v2=` and the HMAC-SHA256, in hex, of the ID, the timestamp and the body, joined by dots |

```ruby
expected = "v2=" + OpenSSL::HMAC.hexdigest("SHA256", secret, "#{id}.#{timestamp}.#{body}")
genuine = signature.split(",").any? { |candidate| ActiveSupport::SecurityUtils.secure_compare(candidate, expected) }
```

Turn away a request whose timestamp is more than a few minutes old, and use the ID to ignore an event you've already handled.

**Making a new secret** keeps the one before it signing for a day: the signature header then holds two values, separated by a comma, so you can switch over without missing anything.

## When a delivery fails

- **It's tried again** six more times, over about 25 hours.
- **Each webhook's page** lists what was sent to it, with every attempt and what came back, and lets you send a delivery again.
- **A webhook that keeps failing is turned off.** Its owner is emailed first, where Campfire sends email, and it's turned off if deliveries are still failing three days later. It can be turned back on from its page.
- **Deliveries are forgotten** a week after they arrive, and a month after they're given up on.

## Running Campfire

- **Webhooks only go to public addresses, over https.** To keep them from part of the internet as well, list its networks in [`SURFGUARD_DENIED_NETWORKS`](configuration.md#security-optional).
- **Deliveries have a queue of their own**, `webhooks`, so a slow receiver never holds up messages.
- **Settings** are in `config/initializers/outgoing_webhooks.rb`.

Webhooks are delivered by [Bullet Train Outgoing Webhooks](https://github.com/bullet-train-co/bullet_train-core/tree/main/bullet_train-outgoing_webhooks), whose own documentation covers the rest.
