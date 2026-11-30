# OpenClaw Docker Deployment (v2026.11.12)

مستودع جاهز لتشغيل أحدث إصدار مستقر من **OpenClaw (`v2026.11.12`)** مع حفظ كامل للبيانات عند إعادة التشغيل، وتفعيل الـ Gateway والـ Control UI والـ Cron والمصادقة التلقائية.

## المميزات المُفعّلة
- **أحدث نسخة رسمية:** مبني على `ghcr.io/openclaw/openclaw:2026.11.12`.
- **حفظ البيانات تلقائياً (Persistence):**
  - `/home/node/.openclaw` (الإعدادات `openclaw.json`، قواعد بيانات SQLite، التوكن، الأجهزة المقترنة).
  - `/home/node/.openclaw/workspace` (ملفات الوكيل والذاكرة `MEMORY.md` والمشاريع).
  - `/home/node/.config/openclaw` (أسرار ومفاتيح المصادقة).
- **توكن دائم تلقائي:** يتم توليد `OPENCLAW_GATEWAY_TOKEN` وحفظه في `/home/node/.openclaw/gateway.token` عند أول تشغيل (أو استخدامه من `.env`) حتى لا يتغير عند إعادة التشغيل.
- **توافق كامل مع منصات الاستضافة (PaaS):** يدعم متغير `PORT` تلقائياً (مع افتراضي `18789`).
- **فحوصات جاهزية مدمجة:** `/healthz` و `/startupz` و `/readyz`.
- **اختبار آلي شامل في GitHub Actions:** يختبر التشغيل، واجهة Control UI، الـ Healthchecks، وبقاء الملفات والتوكن بعد حذف الحاوية وإعادة إنشائها.

## التشغيل عبر Docker Compose

```bash
cp .env.example .env
# أضف مفاتيح الموديلات المطلوبة في .env مثل OPENROUTER_API_KEY أو OPENAI_API_KEY
docker compose up -d
```

ثم افتح لوحة التحكم:
`http://127.0.0.1:18789/`

ولقراءة توكن الدخول التلقائي:
```bash
docker exec openclaw-gateway cat /home/node/.openclaw/gateway.token
```
