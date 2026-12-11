# filter-service · Estado

## Estado actual

- **Versión**: 0.1.0
- **Rama estable**: `main`
- **Última modificación**: scoring por conteo de keywords operativo, con overrides por request.

### Qué está hecho

- [x] `POST /filter` operativo, recibe ofertas y devuelve las que pasan el umbral ordenadas por score.
- [x] `GET /config` expone keywords y min_score vigentes.
- [x] `GET /health` responde ok.
- [x] Scoring simple: `hits / total_keywords`, case-insensitive sobre `titulo + descripcion`.
- [x] Overrides opcionales de `keywords` y `min_score` por request (sin tocar `.env`).
- [x] Pydantic v2 con `extra="forbid"` en el body.
- [x] Tests que cubren: puntaje correcto, ordenamiento, descarte por umbral, `GET /config`.

## Pendientes específicos

- [ ] **Scoring ponderado**: hoy todas las keywords pesan igual. Ponderar por importancia (ej. `python:2, fastapi:1.5, sql:1`) sería más preciso.
- [ ] **Soporte a frases multi-palabra**: hoy `"power bi"` funciona porque es `in text`, pero el matching no respeta límites de palabra. Pasar a regex con `\b` evitaría falsos positivos tipo `superbi` → `power bi`.
- [ ] **Stopwords + stemming**: hoy `python` no matchea `pythonista`. Usar `nltk` o similar si vale la pena la dependencia.
- [ ] **Blacklist de keywords** que descartan la oferta aunque el score la apruebe (ej. `"ventas"`, `"call center"`).
- [ ] Reglas por `nivel` (practicante vs junior) y `modalidad` (presencial, remoto, híbrido) — hoy no se consideran.

## Decisiones pendientes

- **¿`GET /config` debería ser `PUT /config` también?** Hoy la config vive en `.env` y requiere redeploy para cambiar. Agregar `PUT /config` con persistencia (archivo `data/config.json` montado como volumen) permitiría editar desde el frontend sin tocar el `.env`. Trade-off: romper la invariante "filter-service es stateless".
- **¿Cambiar a un modelo de ML?** Para un sistema simple como PracticasAlert el conteo de keywords es suficiente y 100% interpretable. Un clasificador supervisado requeriría dataset etiquetado y perdería interpretabilidad.

## Pendientes de documentación

- [ ] Ejemplos reales del impacto de cada keyword en el score final (sensibilidad).
- [ ] Guía de cómo elegir `min_score`: qué tasa de filtrado produce cada valor sobre el dataset histórico.
