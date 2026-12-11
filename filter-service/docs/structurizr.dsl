workspace "filter-service" "C3 del microservicio filter-service — componentes internos siguiendo el patrón DDD por capas: Router → Service → Strategy. Puro CPU, sin dependencias externas." {

    model {

        n8n = softwareSystem "n8n Orchestrator" "Dispara el pipeline diariamente" "ExternalSystem"

        filterService = softwareSystem "filter-service" "Microservicio FastAPI stateless que puntúa y filtra ofertas por keywords técnicas" "FilterService" {

            filterRouter = container "FilterRouter" "Punto de entrada REST: POST /filter, GET /config, GET /health. Aplica validación Pydantic con extra='forbid' y delega al service." "FastAPI Router" "Controller"

            group "application" {
                filterOfertasService = container "FilterOfertasService" "Lógica de negocio: recorre la lista, calcula el score por oferta y descarta las que no superan el umbral." "Python Module (function filter_ofertas)" "Service"
                scoreOfertaService = container "ScoreOfertaService" "Fórmula de scoring: hits de keywords / total_keywords, en [0, 1]. Case-insensitive sobre titulo + descripcion." "Python Module (function score_oferta)" "Service"
            }

            group "domain" {
                ofertaSchema = container "OfertaIn (schema)" "Pydantic v2 con extra='forbid'. Shape común para las ofertas de entrada y salida." "Pydantic BaseModel" "DomainSchema"
                filterRequest = container "FilterRequest (schema)" "Envuelve la lista a filtrar + overrides opcionales de keywords y min_score para experimentos." "Pydantic BaseModel" "DomainSchema"
                filterConfigSchema = container "FilterConfig (schema)" "Shape de la respuesta de GET /config: keywords + min_score vigentes." "Pydantic BaseModel" "DomainSchema"
            }

            group "cross-cutting" {
                settings = container "Settings" "Variables de entorno tipadas. Parseo CSV de FILTER_KEYWORDS, validación de rango de FILTER_MIN_SCORE." "pydantic-settings" "Config"
            }
        }

        // ── Flujo de entrada ─────────────────────────────────────────────────
        n8n -> filterRouter "POST /filter con el array de ofertas scrapeadas" "HTTPS / JSON"

        // ── Router → Services ────────────────────────────────────────────────
        filterRouter -> filterOfertasService "filter_ofertas(ofertas, keywords, min_score)"
        filterRouter -> filterRequest "Valida el body"
        filterRouter -> filterConfigSchema "Serializa /config"

        // ── Services internos ───────────────────────────────────────────────
        filterOfertasService -> scoreOfertaService "Calcula el score de cada oferta"
        filterOfertasService -> ofertaSchema "Produce (copia inmutable con score asignado)"

        // ── Config transversal ──────────────────────────────────────────────
        filterRouter -> settings "Lee keywords y min_score por defecto (si la request no los override)"
    }

    views {
        container filterService "Componentes_Filter" {
            include *
            autolayout lr
            description "Diagrama de Componentes (C3) de filter-service: Router → FilterService → ScoreService. Stateless, sin BD, sin red saliente — CPU puro."
        }

        styles {
            element "Software System" {
                background #3E8ACC
                color #ffffff
            }
            element "FilterService" {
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
            element "Config" {
                shape Component
                background #DDDDDD
                color #000000
            }
        }
    }
}
