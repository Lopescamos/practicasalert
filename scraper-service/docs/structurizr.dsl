workspace "scraper-service" "C3 del microservicio scraper-service — componentes internos siguiendo el patrón DDD por capas: Router → Service → Client" {

    model {

        n8n = softwareSystem "n8n Orchestrator" "Dispara el pipeline diariamente" "ExternalSystem"
        practicasPe = softwareSystem "practicas.pe" "Portal peruano de ofertas de prácticas" "ExternalSystem"
        bumeran = softwareSystem "Bumeran" "Bolsa de empleo general" "ExternalSystem"

        scraperService = softwareSystem "scraper-service" "Microservicio FastAPI stateless que extrae ofertas de portales de empleo peruanos" "ScraperService" {

            scrapeRouter = container "ScrapeRouter" "Punto de entrada REST: GET /scrape, GET /health. Delega al service, formatea la respuesta y maneja el handler global de errores." "FastAPI Router" "Controller"

            group "application" {
                scrapeService = container "ScrapeService" "Lógica de negocio: ejecuta todos los clientes en paralelo (asyncio.gather), loguea los que fallen sin tumbar al resto y deduplica ofertas por id." "Python Class" "Service"
            }

            group "domain" {
                ofertaSchema = container "OfertaIn (schema)" "Pydantic v2 con extra='forbid'. Shape común para todas las ofertas extraídas. id = SHA1(url)[:24]." "Pydantic BaseModel" "DomainSchema"
                fuenteEnum = container "Fuente (enum)" "Enum: practicas_pe | bumeran. Identifica el portal de origen." "Python Enum" "DomainSchema"
            }

            group "infrastructure" {
                scraperClientPort = container "ScraperClient (port)" "Protocol que define el método async fetch() → list[OfertaIn]. Permite agregar más portales sin tocar el service." "Python Protocol" "Port"
                practicasPeClient = container "PracticasPeClient" "Implementa ScraperClient para practicas.pe. Usa httpx + BeautifulSoup. Selectores CSS tolerantes a cards mal formadas." "httpx + BeautifulSoup" "Client"
                bumeranClient = container "BumeranClient" "Implementa ScraperClient para Bumeran. Mismo patrón que PracticasPeClient con selectores específicos del portal." "httpx + BeautifulSoup" "Client"
            }

            group "cross-cutting" {
                config = container "Settings" "Variables de entorno tipadas con pydantic-settings. URLs de los portales, User-Agent, timeout." "pydantic-settings" "Config"
            }
        }

        // ── Flujo de entrada ─────────────────────────────────────────────────
        n8n -> scrapeRouter "GET /scrape" "HTTPS / JSON"

        // ── Router → Service ────────────────────────────────────────────────
        scrapeRouter -> scrapeService "run_scrape()" "Async call"

        // ── Service → Infraestructura ───────────────────────────────────────
        scrapeService -> scraperClientPort "Invoca fetch() en todos los clientes en paralelo" "asyncio.gather"
        scrapeService -> ofertaSchema "Produce y deduplica por id"

        scraperClientPort -> practicasPeClient "Implementado por"
        scraperClientPort -> bumeranClient "Implementado por"

        // ── Clientes → Sistemas externos ────────────────────────────────────
        practicasPeClient -> practicasPe "GET HTML del listado" "HTTPS"
        bumeranClient -> bumeran "GET HTML del listado" "HTTPS"

        // ── Config transversal ──────────────────────────────────────────────
        scrapeService -> config "Lee timeout y User-Agent"
        practicasPeClient -> config "Lee URL base"
        bumeranClient -> config "Lee URL base"
    }

    views {
        container scraperService "Componentes_Scraper" {
            include *
            autolayout lr
            description "Diagrama de Componentes (C3) de scraper-service: Router → Service → Clients (puerto + dos adaptadores). Stateless, sin base de datos."
        }

        styles {
            element "Software System" {
                background #3E8ACC
                color #ffffff
            }
            element "ScraperService" {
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
            element "Port" {
                shape Hexagon
                background #0BA37F
                color #ffffff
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
