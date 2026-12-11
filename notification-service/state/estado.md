# notification-service · Estado

## Estado actual

- **Versión**: 0.1.0
- **Rama estable**: `main`
- **Última modificación**: cliente de Telegram y lógica de marcado en storage-service operativos.

### Qué está hecho

- [x] `POST /notify` operativo, acepta `OfertaIn[]`.
- [x] `GET /health` responde ok.
- [x] Mensaje en Markdown con formato `*PracticasAlert* — N ofertas nuevas` + viñetas con `[titulo](url)` y score.
- [x] Truncado a 10 ofertas con `_y K más…_` para respetar el límite de 4096 chars de Telegram.
- [x] Llamada a storage-service `POST /ofertas/{id}/notificada` después del envío a Telegram.
- [x] Guardado tolerante: si la marca en storage falla, se loguea pero no se aborta el response.
- [x] 503 con mensaje claro si `TELEGRAM_BOT_TOKEN` o `TELEGRAM_CHAT_ID` están vacíos.
- [x] Tests con `FakeTelegram` (sin salir a internet) + test de 503 sin configuración.

## Pendientes específicos

### Mensajería

- [ ] **Soporte a varios canales**: hoy solo Telegram. Separar el `TelegramClient` en `NotificationChannel` + adaptadores (Telegram, Email SMTP, Teams via webhook, Slack).
- [ ] **Deduplicación por tanda**: hoy si n8n reintenta `POST /notify` con las mismas ofertas, se envía dos veces el mensaje. Guardar un hash de la tanda en memoria durante N minutos.
- [ ] **Reintentos a Telegram** con backoff exponencial — hoy un 429 (rate limit) tumba el request.
- [ ] Soporte a **inline keyboards** de Telegram: botones "Ver oferta" y "Marcar como leída".
- [ ] Soporte a **Telegram threading**: una oferta por mensaje con threading, en lugar de resumen de 10.

### Formateo

- [ ] Agrupar las ofertas por empresa (si hay 3 del BCP, no mostrarlas separadas).
- [ ] Mostrar la **latencia de detección** por oferta (ej. "publicada hace 2 h").
- [ ] i18n: hoy el mensaje está hardcodeado en español.

### Observabilidad

- [ ] Métrica: cuántas ofertas se enviaron por día / por semana (hoy solo logs).
- [ ] Dead-letter: si una oferta nunca logra marcarse como notificada, debería terminar en un endpoint `/notifications/failed` para revisión manual.

## Decisiones pendientes

- **¿Enviar un mensaje aunque la lista sea vacía?** Hoy sí — se envía "No hay ofertas nuevas en este ciclo." Argumentos:
  - A favor: el candidato sabe que el pipeline sí corrió.
  - En contra: ruido diario en el chat de Telegram.
  - Alternativa: enviar un resumen semanal si no hubo nada en los últimos 7 días.
- **¿Encolar los envíos?** Hoy es síncrono dentro del request de n8n. Si Telegram se cae, el pipeline se cae. Agregar Redis/RabbitMQ sería robusto pero suma una pieza de infra.
- **¿Separar las notificaciones por `fuente`?** Un mensaje por practicas.pe y otro por Bumeran. Hoy van mezcladas.

## Pendientes de documentación

- [ ] Guía paso a paso de cómo crear el bot con BotFather y obtener el `TELEGRAM_CHAT_ID` (hoy no está documentado en el repo).
- [ ] Ejemplos reales del mensaje renderizado (screenshot).
