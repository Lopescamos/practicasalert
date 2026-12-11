# scraper-service · Estado

## Estado actual

- **Versión**: 0.1.0
- **Rama estable**: `main`
- **Última modificación**: implementación inicial de los dos clientes (practicas.pe + Bumeran) y el service de orquestación paralela.

### Qué está hecho

- [x] `GET /scrape` operativo, devuelve `OfertaIn[]` deduplicado por id.
- [x] `GET /health` responde `{"service": "scraper-service", "status": "ok"}`.
- [x] Clientes `PracticasPeClient` y `BumeranClient` con parsing tolerante a cards mal formadas.
- [x] Service con `asyncio.gather` + `return_exceptions=True` — un cliente caído no tumba al otro.
- [x] Logs JSON estructurados por línea en cada fallo de cliente.
- [x] Pydantic v2 con `extra="forbid"` en el schema.
- [x] Dockerfile con healthcheck configurado.
- [x] Tests con `FakeClient` (sin salir a internet).

### Qué shape de contrato expone

- `OfertaIn` con `id = sha1(url)[:24]`, `score = null`, `fuente ∈ {practicas_pe, bumeran}`.
- Duplicado del contrato maestro que vive en storage-service.

## Pendientes específicos

- [ ] **Validar selectores CSS contra el HTML real** de practicas.pe y Bumeran — hoy los selectores son educated-guess (`article.job`, `.sc-aviso`, etc.) y pueden no acertar en producción.
- [ ] Rate-limiting o delay entre requests para no abusar de los portales (ej. `asyncio.sleep(1)` entre páginas).
- [ ] Paginación: hoy solo scrapea la **primera página** de cada portal. Agregar bucle con `?page=N` y cutoff por fecha de publicación.
- [ ] Guardar HTML crudo (opcional) en un volumen compartido para poder re-parsear sin volver a pegarle al portal.
- [ ] Extraer **descripción completa** de cada oferta — hoy el scrape del listado la deja vacía; habría que seguir el link al detalle.
- [ ] Agregar un tercer cliente para **computrabajo.com.pe** (cuarto portal con sección de prácticas).

## Decisiones pendientes

- **¿Usar Playwright en lugar de httpx+BeautifulSoup?** Si los portales empiezan a cargar las ofertas por JavaScript, BeautifulSoup deja de ver nada. Costo: imagen Docker 10× más pesada y scraping más lento.
- **¿Respeta robots.txt?** Hoy el servicio no lo consulta. Decidir si se agrega un chequeo al inicio de cada scrape.
- **¿User-Agent con contacto del dueño?** Hoy es `PracticasAlertBot/0.1`. Agregar email de contacto es buena práctica si el scraping se vuelve regular.

## Pendientes de documentación

- [ ] Añadir ejemplos de HTML real de cada portal al repo, en `scraper-service/tests/fixtures/`, para que los tests sean más representativos.
