workspace "storage-service" "C3 del microservicio storage-service — único micro del sistema con base de datos. DDD por capas con Router → Service → Repository → PostgreSQL." {

    model {

        n8n = softwareSystem "n8n Orchestrator" "Dispara el pipeline, llama a /check, /save, /runs" "ExternalSystem"
        notificationService = softwareSystem "notification-service" "Llama a /ofertas/{id}/notificada tras cada envío por Telegram" "ExternalSystem"
        frontend = softwareSystem "Frontend (React)" "Consume /ofertas, /runs, /kpis para el dashboard" "ExternalSystem"

        storageService = softwareSystem "storage-service" "Microservicio FastAPI con PostgreSQL. Único guardián del estado del sistema." "StorageService" {

            group "controllers" {
                healthRouter = container "HealthRouter" "GET /health con chequeo activo de PostgreSQL (SELECT 1)." "FastAPI Router" "Controller"
                ofertasRouter = container "OfertasRouter" "POST /check, /save; GET /ofertas; POST /ofertas/{id}/notificada." "FastAPI Router" "Controller"
                runsRouter = container "RunsRouter" "POST /runs, GET /runs." "FastAPI Router" "Controller"
                kpisRouter = container "KpisRouter" "GET /kpis — métricas agregadas que alimentan el dashboard." "FastAPI Router" "Controller"
            }

            group "application" {
                checkQuery = container "CheckRequest / CheckResponse" "Shape del comando de idempotencia: dado ids[], devolver nuevos y existentes." "Pydantic BaseModel" "Query"
                saveCommand = container "SaveRequest / SaveResponse" "Shape del comando de persistencia: dado OfertaIn[], devolver cuántas y cuáles se guardaron." "Pydantic BaseModel" "Command"
                markNotifiedCommand = container "MarkNotifiedCommand" "Comando implícito ejecutado por POST /ofertas/{id}/notificada." "FastAPI endpoint handler" "Command"
                kpisQuery = container "DashboardKpisQuery" "Query compuesta: calcula total, nuevas hoy, tasa, latencia, score promedio y semáforo." "FastAPI endpoint handler" "Query"
            }

            group "domain" {
                ofertaSchema = container "OfertaIn / Oferta (schema)" "Pydantic v2 con extra='forbid'. Diferencia entre entrada (OfertaIn) y entidad persistida (Oferta con campos de ciclo de vida)." "Pydantic BaseModel" "DomainSchema"
                pipelineRunSchema = container "PipelineRunIn / PipelineRun (schema)" "Shape de las métricas por ejecución del pipeline." "Pydantic BaseModel" "DomainSchema"
                ofertaModel = container "OfertaORM (model)" "Mapped[] SQLAlchemy sobre la tabla ofertas." "SQLAlchemy 2 ORM" "DomainModel"
                pipelineRunModel = container "PipelineRunORM (model)" "Mapped[] SQLAlchemy sobre la tabla pipeline_runs." "SQLAlchemy 2 ORM" "DomainModel"
            }

            group "repositories" {
                ofertaRepository = container "OfertaRepository" "Encapsula consultas sobre ofertas: exists_ids(), save_new() con ON CONFLICT DO NOTHING, list_ofertas() con filtros, mark_notificada()." "Python Class + SQLAlchemy" "Repository"
                pipelineRunRepository = container "PipelineRunRepository" "Encapsula consultas sobre pipeline_runs: save() con merge(), list_recent(), last()." "Python Class + SQLAlchemy" "Repository"
            }

            group "infrastructure" {
                database = container "database.py" "Engine SQLAlchemy + SessionLocal + Base declarativa + dependency get_db() para FastAPI." "SQLAlchemy 2" "Infrastructure"
                alembic = container "Alembic" "Gestión de migraciones. Corre automáticamente al arrancar el contenedor (alembic upgrade head)." "Alembic" "Infrastructure"
                config = container "Settings" "Variables de entorno tipadas (DATABASE_URL)." "pydantic-settings" "Config"
            }
        }

        postgres = softwareSystem "PostgreSQL 16" "Base de datos relacional. Tablas: ofertas (historial + idempotencia), pipeline_runs (métricas)." "Database"

        // ── Flujo de entrada ─────────────────────────────────────────────────
        n8n -> ofertasRouter "POST /check, POST /save" "HTTPS / JSON"
        n8n -> runsRouter "POST /runs (al cierre del pipeline)" "HTTPS / JSON"
        notificationService -> ofertasRouter "POST /ofertas/{id}/notificada" "HTTPS / JSON"
        frontend -> ofertasRouter "GET /ofertas" "HTTPS / JSON"
        frontend -> runsRouter "GET /runs" "HTTPS / JSON"
        frontend -> kpisRouter "GET /kpis" "HTTPS / JSON"
        n8n -> healthRouter "GET /health" "HTTPS / JSON"

        // ── Controllers → Application ────────────────────────────────────────
        ofertasRouter -> checkQuery "Valida body de /check"
        ofertasRouter -> saveCommand "Valida body de /save"
        ofertasRouter -> markNotifiedCommand "Ejecuta /ofertas/{id}/notificada"
        runsRouter -> pipelineRunSchema "Valida body y serializa respuesta"
        kpisRouter -> kpisQuery "Ejecuta query agregada"

        // ── Application → Domain ────────────────────────────────────────────
        saveCommand -> ofertaSchema "Produce Oferta[] a devolver"
        checkQuery -> ofertaSchema "Lee ids"
        markNotifiedCommand -> ofertaSchema "Actualiza notificada=true + fecha_notificacion"
        kpisQuery -> ofertaModel "Agrega sobre ofertas"
        kpisQuery -> pipelineRunModel "Lee el último run"

        // ── Application → Repositories ──────────────────────────────────────
        ofertasRouter -> ofertaRepository "Delega persistencia"
        runsRouter -> pipelineRunRepository "Delega persistencia"
        kpisRouter -> pipelineRunRepository "last()"

        // ── Domain schemas ↔ Domain models ──────────────────────────────────
        ofertaRepository -> ofertaModel "Mapea OfertaIn → OfertaORM y viceversa"
        pipelineRunRepository -> pipelineRunModel "Mapea PipelineRunIn → PipelineRunORM"

        // ── Repositories → Infrastructure ──────────────────────────────────
        ofertaRepository -> database "get_db() session"
        pipelineRunRepository -> database "get_db() session"
        healthRouter -> database "Ejecuta SELECT 1 para el health check"
        database -> postgres "Lee/Escribe vía psycopg" "JDBC-like"
        alembic -> postgres "Aplica migraciones al arranque" "DDL"

        // ── Config transversal ─────────────────────────────────────────────
        database -> config "DATABASE_URL"
        alembic -> config "DATABASE_URL (override en env.py)"
    }

    views {
        container storageService "Componentes_Storage" {
            include *
            autolayout lr
            description "Diagrama de Componentes (C3) de storage-service: Controllers → Application (commands/queries) → Repositories → PostgreSQL. Único microservicio con base de datos."
        }

        styles {
            element "Software System" {
                background #3E8ACC
                color #ffffff
            }
            element "StorageService" {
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
            element "Command" {
                shape Circle
                background #C22777
                color #ffffff
            }
            element "Query" {
                shape Ellipse
                background #42B8C2
                color #ffffff
            }
            element "DomainSchema" {
                background #F0EB0A
                color #000000
            }
            element "DomainModel" {
                shape Component
                background #F4B400
                color #000000
            }
            element "Repository" {
                shape Diamond
                background #F0EB0A
                color #000000
            }
            element "Database" {
                shape Cylinder
                background #1E7C3A
                color #ffffff
            }
            element "Infrastructure" {
                shape Component
                background #DDDDDD
                color #000000
            }
            element "Config" {
                shape Component
                background #BBBBBB
                color #000000
            }
        }
    }
}
