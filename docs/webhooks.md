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
| `ping` | The webhook is added, changed or turned back on, or its owner sends one from its page |

A `ping` goes to that webhook alone, whatever kinds of event it's set to get. It shows that requests arrive and that their signatures check out.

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
- A ping's `data` is empty, and its subject is the webhook.

Answer with a `2xx` status within 15 seconds. Anything else, a redirect included, counts as a failure.

## Checking the signature

A webhook's signing secret is shown once, when the webhook is added. Requests are signed as [Standard Webhooks](https://www.standardwebhooks.com/) are, so one of [its libraries](https://github.com/standard-webhooks/standard-webhooks#reference-implementations) can check them, given the secret, the body as it arrived and three headers:

| Header | What it holds |
|---|---|
| `Webhook-Id` | The event's ID, the same on every attempt at delivering it |
| `Webhook-Timestamp` | When the request was signed, in seconds since 1970 |
| `Webhook-Signature` | `v1,` and the HMAC-SHA256, in Base64, of the ID, the timestamp and the body, joined by dots |

```ruby
headers = %w[ webhook-id webhook-timestamp webhook-signature ].index_with { |name| request.headers[name] }
event = StandardWebhooks::Webhook.new(secret).verify(request.raw_post, headers)
```

The libraries turn away a request whose timestamp is more than a few minutes old. Use the ID to ignore an event you've already handled: it can arrive again days later, when it's tried again or sent again from the webhook's page.

To check without a library, the same requests carry `X-Webhook-Campfire-Id`, `X-Webhook-Campfire-Timestamp` and `X-Webhook-Campfire-Signature`, which is `v2=` and the HMAC-SHA256, in hex, of the same three, keyed with the secret as it's written:

```ruby
expected = "v2=" + OpenSSL::HMAC.hexdigest("SHA256", secret, "#{id}.#{timestamp}.#{body}")
genuine = signature.split(",").any? { |candidate| ActiveSupport::SecurityUtils.secure_compare(candidate, expected) }
```

**Making a new secret** keeps the one before it signing for a day: both signature headers then hold two signatures, so you can switch over without missing anything.

## When a delivery fails

- **It's tried again** nine more times, over about three days. A receiver that answers with a `Retry-After` header is given that long before the next try, up to a day.
- **Each webhook's page** lists what was sent to it, with every attempt and what came back. From there you can send a delivery again, delivered or not, or send again everything from between two times.
- **A webhook that keeps failing is turned off.** Its owner is emailed first, where Campfire sends email, and it's turned off if deliveries are still failing three days later. It can be turned back on from its page.
- **Deliveries are forgotten** a week after they arrive, and a month after they're given up on.

## Running Campfire

- **Webhooks only go to public addresses, over https.** To keep them from part of the internet as well, list its networks in [`SURFGUARD_DENIED_NETWORKS`](configuration.md#security-optional).
- **Deliveries have a queue of their own**, `webhooks`, so a slow receiver never holds up messages.
- **Settings** are in `config/initializers/outgoing_webhooks.rb`.

Webhooks are delivered by [Bullet Train Outgoing Webhooks](https://github.com/bullet-train-co/bullet_train-core/tree/main/bullet_train-outgoing_webhooks), whose own documentation covers the rest.
