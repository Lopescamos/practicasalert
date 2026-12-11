workspace "notification-service" "C3 del microservicio notification-service — componentes internos siguiendo el patrón DDD por capas: Router → Service → Clients (Telegram + storage-service)." {

    model {

        n8n = softwareSystem "n8n Orchestrator" "Al final del pipeline, invoca POST /notify con las ofertas nuevas" "ExternalSystem"
        telegramApi = softwareSystem "Telegram Bot API" "api.telegram.org/bot{token}/sendMessage" "ExternalSystem"
        storageService = softwareSystem "storage-service" "Expone POST /ofertas/{id}/notificada para marcar ofertas como ya notificadas" "ExternalSystem"

        notificationService = softwareSystem "notification-service" "Microservicio FastAPI stateless que arma y envía el resumen por Telegram" "NotificationService" {

            notifyRouter = container "NotifyRouter" "Punto de entrada REST: POST /notify, GET /health. Valida config (503 si faltan vars de Telegram) y delega al service." "FastAPI Router" "Controller"

            group "application" {
                notifyService = container "NotifyService" "Lógica de negocio: delega el formateo del mensaje, llama al cliente de Telegram y, al éxito, marca cada oferta como notificada en storage-service. Tolera fallos de la marca sin abortar." "Python Module (function notify_all)" "Service"
                buildMessageService = container "BuildMessageService" "Función pura que arma el Markdown del resumen. Trunca a las 10 ofertas más relevantes para respetar el límite de 4096 chars de Telegram." "Python Module (function build_message)" "Service"
            }

            group "domain" {
                ofertaSchema = container "OfertaIn (schema)" "Pydantic v2 con extra='forbid'. Shape común para las ofertas de entrada." "Pydantic BaseModel" "DomainSchema"
                notifyRequest = container "NotifyRequest (schema)" "Envuelve la lista de ofertas a enviar." "Pydantic BaseModel" "DomainSchema"
            }

            group "infrastructure" {
                telegramClient = container "TelegramClient" "Wrapper mínimo del Bot API: POST sendMessage con parse_mode=Markdown y disable_web_page_preview=true. Timeout 10s." "httpx" "Client"
                storageClient = container "StorageServiceClient (inline)" "Llamadas HTTP directas a storage-service/ofertas/{id}/notificada dentro del service. Timeout 5s. Errores logueados, no propagados." "httpx AsyncClient" "Client"
                settings = container "Settings" "Variables de entorno: TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID, STORAGE_SERVICE_URL." "pydantic-settings" "Config"
            }
        }

        // ── Flujo de entrada ─────────────────────────────────────────────────
        n8n -> notifyRouter "POST /notify con ofertas nuevas" "HTTPS / JSON"

        // ── Router → Application ────────────────────────────────────────────
        notifyRouter -> notifyRequest "Valida body"
        notifyRouter -> notifyService "notify_all(ofertas)"
        notifyRouter -> settings "Valida que token y chat_id estén presentes (sino 503)"

        // ── Application → Infrastructure ───────────────────────────────────
        notifyService -> buildMessageService "build_message(ofertas) → Markdown"
        notifyService -> telegramClient "send_markdown(text)"
        notifyService -> storageClient "POST /ofertas/{id}/notificada (por cada oferta)"
        notifyService -> ofertaSchema "Itera ofertas y toma id para marcar"

        // ── Infrastructure → Sistemas externos ─────────────────────────────
        telegramClient -> telegramApi "POST sendMessage" "HTTPS / JSON (Bot token en URL)"
        storageClient -> storageService "POST /ofertas/{id}/notificada" "HTTPS / JSON"

        // ── Config ─────────────────────────────────────────────────────────
        telegramClient -> settings "TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID"
        storageClient -> settings "STORAGE_SERVICE_URL"
    }

    views {
        container notificationService "Componentes_Notification" {
            include *
            autolayout lr
            description "Diagrama de Componentes (C3) de notification-service: Router → NotifyService → (TelegramClient, StorageServiceClient). Stateless, sin base de datos."
        }

        styles {
            element "Software System" {
                background #3E8ACC
                color #ffffff
            }
            element "NotificationService" {
                background #438DD5
                color #ffffff
            }
            element "ExternalSystem" {
                background #999999
                color #ffffff
            }
            element "Controller" {
                shape RoundedBox
                background #1D75F0
                color #ffffff
            }
            element "Service" {
                shape Hexagon
                background #169923
                color #ffffff
            }
            element "DomainSchema" {
                background #F0EB0A
                color #000000
            }
            element "Client" {
                shape Folder
                background #785BA1
                color #ffffff
            }
            element "Config" {
                shape Component
                background #DDDDDD
                color #000000
            }
        }
    }
}
