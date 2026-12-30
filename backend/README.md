# Resume Builder AI proxy

A small AWS Lambda that lets the app use a free AI model without shipping any API key. It holds your provider key, gives each device an anonymous signed token, and limits usage.

```
iPhone  --POST /v1/register-->  Lambda  (returns a signed token)
iPhone  --POST /v1/chat------>  Lambda  --> Gemini (or any OpenAI-compatible API)
                                  |
                              DynamoDB (daily counters, auto-expire)
```

## Limits (all configurable)

| Limit | Default | Purpose |
| --- | --- | --- |
| Per device per day | 40 calls | Fair use |
| Global per day | 1000 calls | Stays under the provider's free quota |
| Registrations per IP per day | 20 | Stops minting endless device IDs |
| Lambda reserved concurrency | 5 | Caps worst-case cost |

Prompt size is capped at 9,000 characters. The server stores no resume text: only counters.

## Deploy

You need the AWS CLI (logged in to your personal account) and the AWS SAM CLI.

```bash
cd backend
npm test                       # 9 tests, no AWS needed
sam build
sam deploy --guided \
  --parameter-overrides \
    GeminiApiKey=YOUR_GEMINI_KEY GroqApiKey=YOUR_GROQ_KEY \
    TokenSecret=$(openssl rand -hex 32)
```

`sam deploy --guided` asks for a stack name and region, and saves answers to `samconfig.toml` (git-ignored). The last line of the output is `ProxyUrl`.

Get a free Gemini key at https://aistudio.google.com/apikey.

## Connect the app

In `project.yml`, set the build setting to the `ProxyUrl` value (it must be https):

```yaml
AI_PROXY_URL: "https://abc123.lambda-url.us-east-1.on.aws/"
```

Run `xcodegen generate` and rebuild. In the app, open the ⋯ menu > AI settings. "Resume Builder free AI" becomes the default cloud choice, and Test connection checks it.

## Try it from a terminal

```bash
URL=https://abc123.lambda-url.us-east-1.on.aws
TOKEN=$(curl -s -X POST $URL/v1/register -d '{"deviceId":"'$(uuidgen)'"}' | python3 -c 'import sys,json;print(json.load(sys.stdin)["token"])')
curl -s -X POST $URL/v1/chat -H "authorization: Bearer $TOKEN" \
  -d '{"instructions":"Be brief.","prompt":"Say hello."}'
```

## Several providers with automatic failover

Add a key for each provider you want. The proxy tries them in `PROVIDER_ORDER` and moves to the next one when a provider is rate limited (429), unreachable, rejects its key, or reaches its own daily budget.

| Provider | Key variable | Default model | Default daily budget |
| --- | --- | --- | --- |
| Gemini | `GEMINI_API_KEY` | `gemini-3.5-flash-lite` | 1000 |
| Groq | `GROQ_API_KEY` | `openai/gpt-oss-120b` | 1000 |
| OpenRouter | `OPENROUTER_API_KEY` | `openrouter/free` | 150 |
| OpenAI (paid) | `OPENAI_API_KEY` | `gpt-4o-mini` | 300 |

Model names change often. If the logs show `failed: 404` for a provider, set `<NAME>_MODEL` in the Lambda environment variables to a current model from that provider's docs. No redeploy is needed.

Per provider you can also set `<NAME>_MODEL`, `<NAME>_URL` and `<NAME>_DAILY` (for example `GROQ_MODEL`). Set budgets just under each provider's real free quota. A provider with no key is skipped. The older `UPSTREAM_*` variables still work as a single provider.

## Switch provider or model

Change `<NAME>_MODEL` (or `PROVIDER_ORDER`) in the Lambda environment variables. The app needs no update.

## Honest limits

- Without App Attest, a determined person can script new device IDs. The per-IP and global caps bound the damage, but they are not a lock. Add Apple App Attest before a wide launch.
- Provider keys are Lambda environment variables, visible to anyone with access to your AWS account. Move them to SSM Parameter Store if you add collaborators.
- Free provider tiers can use prompts to improve models. Say so in your privacy policy.
- Set an AWS Budget alert (for example 5 USD) as a safety net.
