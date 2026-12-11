# devops_007d_ols — Pipeline DevOps para el Microservicio de Catálogo (ms-productos)

## 1. Introducción y Propósito del Proyecto

Este repositorio contiene el microservicio `ms-productos` (catálogo de productos),
desarrollado en Spring Boot, sobre el que se implementa un flujo DevOps completo del
curso Ingeniería DevOps: control de versiones con GitFlow, integración y entrega continua
con GitHub Actions, contenedores con Docker y Docker Compose, orquestación con
Kubernetes (kind) con service mesh Istio, pruebas de aceptación, escaneo de seguridad y monitoreo.

**Integrantes:** Javier Romero (Fakiier) — Catalina Campos (miucat05)

**Stack técnico:** Java 21, Spring Boot 3.5.15, Maven, MySQL (producción) / H2 (tests),
Spring Security con JWT, Eureka Client, Flyway, JaCoCo, Snyk, Trivy, gitleaks, SonarQube Cloud,
Dependabot, Docker, Docker Compose, Kubernetes (kind) con HPA, Istio, Prometheus, Grafana, Loki y Alloy.

## 2. Estrategia de Ramificación y Justificación

Se implementó **GitFlow** como modelo de ramificación. Se eligió este modelo porque:

- El encargo requería explícitamente ramas diferenciadas para desarrollo (`develop`), 
  producción (`main`), nuevas funcionalidades (`feature/*`) y arreglos urgentes (`hotfix/*`).
- Al trabajar en pareja sobre el mismo microservicio, GitFlow nos permitió que cada uno
  desarrolle su propia trabajo en una rama independiente sin afectar el trabajo 
  del otro, integrando los cambios de forma controlada mediante pull Requests.
- Separar `main` de `develop` permitió mantener siempre una versión estable del 
  microservicio, mientras el trabajo en curso se valida en `develop` antes de integrarse.

Ramas utilizadas en este repositorio:
- `main`: versión estable del microservicio
- `develop`: rama de integración de los cambios en desarrollo
- `feature/busqueda-productos`: nuevo endpoint para verificar existencia de un producto
- `feature/<validacion-stock>`: validación de stock no negativo al crear un producto
- `hotfix/<corregir-validacion-producto>`: corrección de la validación de existencia de producto
- `feature/ajuste-dockerfile` y `feature/docker-compose`: Dockerfile y Docker Compose del microservicio
- `feature/pipeline-ep2`: pipeline de CI (pruebas, reporte HTML y publicación en ghcr.io)
- `feature/escalabilidad-k8s`: réplicas, HPA y probes de Actuator
- `feature/ajustes-seguridad-menores`: vencimiento de excepciones de Snyk, clave de Grafana y Dependabot
- `fix/sonar-excluir-scripts-cobertura`: ajuste del análisis de Sonar
- `docs/readme-eft`: actualización de esta documentación
- `feature/istio-aceptacion`: service mesh con Istio y pruebas de aceptación antes de producción
- `feature/ajustes-finales-eft`: pruebas dentro del contenedor, Sonar en Pull Requests y auditoría en el CI

### Comparación con otros modelos de ramificación

| Modelo | Cómo funciona | Cuándo conviene en un equipo en la nube | Limitación |
|---|---|---|---|
| **GitFlow** (el que usamos) | Ramas permanentes `main` y `develop`; ramas temporales `feature/*`, `hotfix/*` y `release/*` | Entregas por versiones, con un entorno de integración (staging) separado de producción y revisión antes de cada paso | Más ramas y merges; puede volverse lento si se publica muchas veces al día |
| **GitHub Flow** | Una sola rama permanente (`main`); cada cambio sale de una rama corta y vuelve por Pull Request, que se despliega al aprobarse | Equipos que despliegan continuamente un solo producto, con buena cobertura de pruebas | No tiene una rama de integración: cada merge debe estar listo para producción |
| **Trunk-based development** | Todos integran a `main` (el *trunk*) varias veces al día con ramas de horas o sin ramas; lo incompleto se oculta con *feature flags* | Equipos con mucha automatización y CI/CD muy rápido | Exige pruebas automatizadas muy completas y disciplina; un error llega a `main` de inmediato |

En nuestro pipeline, GitFlow se refleja directamente en el CI/CD: `develop` despliega en **staging** y corre las pruebas de aceptación, y `main` despliega en **producción** con aprobación de un revisor.

## 3. Convenciones de Commits y Naming de Ramas

**Formato de mensajes de commit:**
- `feat:` nueva funcionalidad
- `fix:` corrección de errores
- `ci:` cambios de automatización
- `docs:` cambios de documentación
- `chore:` configuración del entorno

Cada mensaje describe qué cambió y por qué (por ejemplo, `feat: Istio en el despliegue y pruebas de aceptacion antes de produccion`), y cuando el cambio lo requiere se agrega un cuerpo con el detalle de la configuración y las decisiones tomadas.

**Naming de ramas:**

| Rama | Sale de | Vuelve a (por Pull Request) | Uso |
|---|---|---|---|
| `main` | — | — | Versión estable; cada push despliega en producción con aprobación |
| `develop` | `main` | `main` | Integración; cada push despliega en staging y corre las pruebas de aceptación |
| `feature/<nombre>` | `develop` | `develop` | Nueva funcionalidad o mejora del pipeline |
| `fix/<nombre>` | `develop` | `develop` | Corrección que no es urgente |
| `docs/<nombre>` | `develop` | `develop` | Cambios solo de documentación |
| `hotfix/<nombre>` | `main` | `main` y `develop` | Arreglo urgente sobre producción |

Los nombres van en minúsculas, con palabras separadas por guiones y describen el cambio (por ejemplo, `feature/escalabilidad-k8s`). Ninguna rama se modifica directamente: todo entra por Pull Request con el pipeline en verde y la aprobación del otro integrante.

## 4. Estrategia de Revisión de Pull Requests

Cada Pull Request fue revisado por el otro integrante del equipo antes de aprobar 
el merge, verificando:

- Que el pipeline de GitHub Actions (CI) pasara en verde antes de mergear.
- Que la rama base del Pull Request fuera la correcta según el tipo de cambio 
  (`develop` para features, `main` para hotfix).
- Que el código compilara sin errores y no rompiera funcionalidad existente.

Se detectó y corrigió durante el desarrollo una inconsistencia entre la ruta 
definida en el controlador (`/exist/{id}`) y la esperada por las pruebas 
(`/exists/{id}`), resuelta mediante un commit adicional de corrección.

## 5. Docker y Docker Compose

Para ejecutar el microservicio con su base de datos:

1. Crear el archivo `.env` a partir del ejemplo (el `.env` no se sube al repositorio):

   ```
   copy .env.example .env
   ```
   El `.env` debe tener definidas, entre otras, `MYSQL_ROOT_PASSWORD`, `JWT_SECRET` y
   (solo para el monitoreo) `GRAFANA_ADMIN_PASSWORD`. La aplicación no arranca sin
   `JWT_SECRET`: la clave de firma de los tokens ya no está escrita en el código.

2. Levantar los servicios:

   ```
   docker compose up --build
   ```

3. Verificar que ambos estén `healthy`:

   ```
   docker compose ps
   ```

4. Detener:

   ```
   docker compose down
   ```

Si cambias `MYSQL_ROOT_PASSWORD` después de haber levantado MySQL, el volumen conserva la
clave anterior y el contenedor queda `unhealthy`. En ese caso, recrea los volúmenes con
`docker compose down -v` y vuelve a levantar.

Para levantar además el monitoreo (Prometheus, Grafana, Loki y Alloy):

```
docker compose -f compose.yaml -f monitoring/compose.monitoring.yaml up --build -d
```

La app queda en el puerto `9095` y MySQL en el `3307`. Los datos de MySQL y los logs de la 
aplicación se guardan en los volúmenes `mysql_data` y `app_logs`, así que no se pierden al hacer 
`docker compose down`.

## 6. Automatización con GitHub Actions (CI/CD)

El repositorio cuenta con un workflow en `.github/workflows/ci.yml` que se ejecuta
automáticamente con cada `push` a ramas `feature/**`, `develop` y `main`, y con cada
`pull request` hacia `develop` o `main`. Usa Java 21 (distribución Temurin) y tiene nueve jobs:

| Job | Qué hace |
|---|---|
| `build` | Descarga el código, configura Java 21 y compila el proyecto con Maven |
| `test` | Ejecuta las pruebas unitarias, verifica la cobertura mínima de JaCoCo (80% de líneas), genera el reporte HTML y lo sube como artefacto |
| `docker-build` | Ejecuta las **pruebas unitarias dentro del contenedor** (etapa `test` del Dockerfile), construye la imagen con Buildx sin publicarla y la escanea con Trivy: informa las vulnerabilidades altas y críticas, y falla si hay alguna crítica que no esté aceptada en `.trivyignore` |
| `audit` | Ejecuta `scripts/audit-repository.ps1`, que verifica 17 controles de cumplimiento del repositorio (permisos mínimos, escaneos, contenedor sin root, límites de recursos, mTLS, etc.); falla si alguno no se cumple |
| `security` | Analiza las dependencias con Snyk (`snyk test`) y el código con Snyk Code; falla si hay vulnerabilidades altas o críticas que no estén aceptadas en `.snyk` |
| `secrets-scan` | Busca secretos en todo el historial del repositorio con gitleaks; falla si encuentra alguno que no esté en `.gitleaksignore` |
| `push-ghcr` | Publica la imagen en ghcr.io (solo en `push` a `develop` o `main`, y solo si `build`, `test`, `security`, `secrets-scan`, `docker-build` y `audit` pasan) |
| `deploy-staging` | En `push` a `develop` o `main`: descarga la imagen publicada, levanta un clúster de Kubernetes (kind) con Istio, despliega MySQL y `ms-productos` (`scripts/k8s-deploy.sh`), ejecuta las **pruebas de aceptación** a través del gateway de Istio (`scripts/acceptance-tests.sh`), publica las métricas del mesh y registra la trazabilidad. Entorno `staging` |
| `deploy-production` | Solo en `push` a `main` y **solo si `deploy-staging` pasó**: requiere la aprobación de un revisor (environment `production`), despliega la misma imagen en un clúster con Istio, hace una prueba de humo y registra la trazabilidad |

Si alguna prueba, la cobertura mínima, el análisis de seguridad, el escaneo de la imagen o
el escaneo de secretos falla, no se publica ni se despliega la imagen.

**Nota sobre cobertura de código:** el proyecto incluye el plugin JaCoCo con una regla de
cobertura mínima de 80% de líneas, que el job `test` hace cumplir. En evaluaciones anteriores
esta regla se omitía con un `skip` y la cobertura rondaba el 48%; se amplió la cobertura con
más pruebas para poder activarla.

**Gestión de secretos:** - Las claves de `01-config.yaml` (MySQL y JWT) son marcadores solo para pruebas locales. En el pipeline se generan claves aleatorias en cada despliegue y se reemplazan antes de aplicar el manifiesto, por lo que no queda ninguna clave real en el repositorio.

### 6.1 Trazabilidad y calidad

#### Flujo del pipeline

```mermaid
flowchart TD
    A[Commit / Pull Request] --> B[build]
    A --> C[test + JaCoCo + reporte HTML]
    A --> D[security: Snyk]
    B --> E[push-ghcr]
    C --> E
    D --> E
    A --> S[secrets-scan: gitleaks]
    B --> K[docker-build + Trivy]
    C --> K
    K --> E
    S --> E
    A --> AU[audit: controles de cumplimiento]
    AU --> E
    E --> F[deploy-staging: Kind + Istio]
    F --> T[Pruebas de aceptación vía Istio]
    T -->|solo main| R{Aprobación del revisor}
    R --> P[deploy-production: Kind + Istio]
    P --> G[Prueba de humo + trazabilidad]
    H[Observabilidad local: Prometheus + Grafana + Loki]
    H --> I[Monitoreo de métricas y logs]
```

#### Cómo se garantiza la trazabilidad

Cada cambio se puede seguir desde el commit hasta el entorno desplegado:

| Etapa | Evidencia |
|---|---|
| Código | Commit con su SHA, en una rama `feature/*`, `develop` o `main`, y Pull Request revisado por el otro integrante |
| Pipeline | Ejecución en la pestaña **Actions**, identificada por su `run_id` |
| Imagen | Publicada en ghcr.io con dos tags: el **SHA del commit** (`ghcr.io/fakiier/devops_007d_ols:<sha>`) y el nombre de la rama (`develop` o `main`) |
| Despliegue | Los jobs `deploy-staging` y `deploy-production` descargan la imagen **por SHA**, así que lo que llega a producción es exactamente la imagen que pasó las pruebas de aceptación en staging |
| Registro | Al terminar el despliegue, el resumen de la ejecución (*Summary*) lista rama, commit, imagen y número de ejecución |
| Entorno | `deploy-staging` usa el environment `staging` (en `develop` y `main`) y `deploy-production` usa `production` (solo en `main`, con aprobación obligatoria). Son entornos de ejecución del workflow: el clúster Kind se crea temporalmente y no corresponde a infraestructura persistente. |
| Pruebas | El reporte HTML queda como artefacto (`reporte-pruebas-html`) en cada ejecución |

#### Cómo se garantiza la calidad

- **Pruebas automatizadas:** 44 pruebas con JUnit 5 y Mockito se ejecutan en cada push y Pull Request. Si una falla, el job `test` falla y no se publica nada.
- **Cobertura mínima:** JaCoCo exige al menos 80% de cobertura de líneas. Si no se cumple, el job `test` falla.
- **Análisis de seguridad en tres capas:** Snyk revisa dependencias y código (`security`), Trivy revisa la imagen Docker ya construida (`docker-build`) y gitleaks revisa secretos en el historial (`secrets-scan`). Un hallazgo grave en cualquiera impide publicar y desplegar.
- **Bloqueo en cadena:** `push-ghcr` solo corre si `build`, `test`, `security`, `secrets-scan` y `docker-build` pasan, `deploy-staging` solo corre si `push-ghcr` termina bien y `deploy-production` solo corre si las pruebas de aceptación de staging pasan.
- **Excepciones controladas:** las vulnerabilidades que hoy no tienen corrección sin migrar a Spring Boot 4 están documentadas una a una en `.snyk` (dependencias) y `.trivyignore` (imagen), cada una con su justificación y una fecha de vencimiento (2027-03-31). Pasada esa fecha dejan de ignorarse y el pipeline falla, así que obligan a revisarlas.
- **Dependencias al día:** Dependabot revisa semanalmente Maven, Docker y GitHub Actions y abre Pull Requests con las actualizaciones.
- **Verificación del despliegue:** después de aplicar los manifiestos en Kubernetes, el pipeline espera con `kubectl rollout status` a que MySQL y `ms-productos` estén listos y ejecuta una prueba de humo contra la API. Si falla, el despliegue falla.
- **Control de cambios:** los cambios entran por Pull Request con el pipeline en verde y revisión del otro integrante. Los permisos del workflow están limitados a lectura, salvo la publicación de paquetes.

### 6.2 Despliegue en Kubernetes

Los manifiestos están en la carpeta `k8s/` y se aplican en orden numérico:

| Archivo | Contenido |
|---|---|
| `00-namespace.yaml` | Namespace `app` |
| `01-config.yaml` | `ConfigMap` con la configuración del microservicio y `Secret` con la clave de MySQL y la clave de firma de JWT |
| `02-mysql.yaml` | MySQL 8 con volumen persistente (`PersistentVolumeClaim`) y su `Service` |
| `03-app.yaml` | `Deployment` de `ms-productos` (con probes y límites de recursos) y su `Service` en el puerto 9095 |
| `04-hpa.yaml` | `HorizontalPodAutoscaler` de `ms-productos`: entre 2 y 4 réplicas, escala al superar 70% de uso de CPU |
| `05-istio.yaml` | Reglas de Istio: `Gateway`, `VirtualService`, `DestinationRule` y `PeerAuthentication` (ver 6.3) |

Puntos importantes del diseño:

- El `Deployment` incluye un *init container* que espera a que MySQL acepte conexiones antes de arrancar la aplicación, porque Flyway migra la base al iniciar.
- Tiene `startupProbe`, `readinessProbe` y `livenessProbe`, y límites de CPU y memoria (`requests` 250m / 384Mi y `limits` 1 CPU / 768Mi).
- La clave de MySQL del archivo `01-config.yaml` es solo para pruebas locales. En el pipeline se genera una clave aleatoria en cada despliegue y se reemplaza antes de aplicar el manifiesto, por lo que no queda ninguna clave real en el repositorio.

- **Alta disponibilidad:** el `Deployment` corre con 2 réplicas y una estrategia `RollingUpdate` con `maxUnavailable: 0`, así una actualización nunca deja el servicio sin pods disponibles.
- **Escalado automático:** el HPA ajusta entre 2 y 4 réplicas según la CPU. Necesita metrics-server, que el pipeline y la prueba local instalan (con `--kubelet-insecure-tls`, necesario en kind).
- **Probes:** usan los endpoints de Actuator (`/actuator/health/liveness` y `/actuator/health/readiness`), que están permitidos en la configuración de seguridad.

**Prueba local (kind + Istio):**

```
docker build -t ms-productos:local .
kind create cluster --name devops
kind load docker-image ms-productos:local --name devops
# Instala metrics-server, Istio y su Prometheus, aplica k8s/ y espera a que todo esté listo
MYSQL_PASS=clave-local JWT_PASS=$(openssl rand -hex 32) bash scripts/k8s-deploy.sh
kubectl -n istio-system port-forward svc/istio-ingressgateway 8080:80
```

Con el túnel abierto, `http://localhost:8080/actuator/health` debe responder `{"status":"UP"}` (pasando por el gateway de Istio). En Windows el script se ejecuta desde Git Bash o WSL.

**En el pipeline:** el job `deploy-staging` crea un clúster Kind efímero dentro de GitHub Actions, descarga la imagen publicada en GHCR identificada por el SHA del commit y ejecuta `scripts/k8s-deploy.sh`, que instala metrics-server e Istio, despliega MySQL y `ms-productos` en el namespace `app` (con el sidecar de Istio inyectado) y verifica que cada pod tenga su sidecar. Luego corre las pruebas de aceptación a través del gateway. En `main`, el job `deploy-production` repite el despliegue con la misma imagen después de la aprobación del revisor.

Se eligió Kind porque permite validar el despliegue de Kubernetes sin contratar infraestructura externa. Cada ejecución crea su propio clúster temporal; el despliegue local realizado en el equipo se mantiene independiente.

### 6.3 Service mesh con Istio

Istio agrega un proxy Envoy (*sidecar*) a cada pod de `ms-productos`. Ese proxy maneja el tráfico de red del servicio y genera métricas de cada solicitud sin cambiar el código de la aplicación. Se instala con el perfil `demo` (pensado para entornos de prueba) y su Prometheus (`samples/addons/prometheus.yaml`).

| Recurso (`k8s/05-istio.yaml`) | Qué hace |
|---|---|
| `Gateway` | Punto de entrada al clúster por el ingress gateway de Istio (puerto 80) |
| `VirtualService` | Publica solo `/api/v1/productos` y `/actuator/health`; `/actuator/prometheus` queda solo dentro del clúster. Timeout de 10 s y reintentos solo ante fallas de conexión (reintentar un 5xx podría duplicar un `POST`) |
| `DestinationRule` | Balanceo `LEAST_REQUEST` entre réplicas, límite de conexiones y *outlier detection*: una réplica con 5 errores 5xx seguidos sale del balanceo por 30 s |
| `PeerAuthentication` | mTLS en modo `STRICT`: `ms-productos` solo acepta tráfico cifrado de otros servicios del mesh |

Decisiones de diseño:

- **MySQL queda fuera del mesh** (`sidecar.istio.io/inject: "false"`): en su protocolo el servidor habla primero, lo que no funciona bien con el proxy. Por lo mismo, el tráfico de la aplicación al puerto 3306 se excluye del sidecar; además, el *init container* que espera a MySQL corre antes de que el proxy exista.
- **`holdApplicationUntilProxyStarts`:** la aplicación no arranca hasta que el sidecar está listo, para que no falle su primera conexión.
- **Recursos del sidecar bajos** (50m de CPU y 64Mi): el HPA suma la CPU de todos los contenedores del pod, así que un sidecar grande distorsionaría el escalado.
- **Métricas:** el Prometheus de Istio recolecta `istio_requests_total` (solicitudes por código de respuesta, origen y destino) y también las métricas de Actuator, gracias a las anotaciones `prometheus.io/*` del pod. Al terminar las pruebas de aceptación, el pipeline consulta ese Prometheus y publica en el resumen la cantidad de solicitudes por código de respuesta.

### 6.4 Pruebas de aceptación antes de producción

`scripts/acceptance-tests.sh` prueba el servicio ya desplegado en staging, entrando por el gateway de Istio igual que un cliente real. Genera tokens JWT firmados con la clave de ese despliegue y verifica 15 criterios:

| Grupo | Criterios |
|---|---|
| Disponibilidad | El servicio responde `UP` y la respuesta pasa por Istio (cabecera `server: istio-envoy`) |
| Seguridad | Se rechazan las solicitudes sin token, con token vencido, con token mal firmado y las de un usuario sin rol `ADMIN` que intenta crear un producto |
| Flujo del catálogo | Un `ADMIN` crea un producto; un usuario lo consulta, lo ve en el listado y en `exists`; el `ADMIN` lo elimina y deja de existir |
| Validaciones | Se rechazan un precio negativo y una categoría distinta de `GAME`/`COMIC`; un producto inexistente responde 404 |

Si un solo criterio falla, el job `deploy-staging` falla y `deploy-production` no se ejecuta. El resultado queda en el resumen de la ejecución y como artefacto (`reporte-aceptacion`).

**Aprobación para producción:** el environment `production` de GitHub está configurado con revisores obligatorios (*Settings → Environments → production → Required reviewers*), así que, aunque las pruebas pasen, el despliegue espera a que un integrante lo apruebe.

### 6.5 Análisis de calidad con SonarQube Cloud

El workflow `.github/workflows/sonar.yml` ejecuta las pruebas, genera el reporte de cobertura de JaCoCo y envía el análisis a SonarQube Cloud. Está configurado con `sonar.qualitygate.wait=true`, así que el job falla si el *quality gate* no se cumple.

**Cuándo se ejecuta:** en cada Pull Request hacia `main` y en cada push a `main`. Como el repositorio es público, el plan gratuito de SonarQube Cloud permite analizar los Pull Requests. En las ramas `feature/*` y en los Pull Requests a `develop`, la calidad se controla con Snyk y con el umbral de cobertura de JaCoCo del job `test`.

**Cómo bloquea el despliegue:** el check `sonar-scan` es obligatorio en la protección de la rama `main`. Si el quality gate falla en el Pull Request, no se puede hacer merge a `main` y, por lo tanto, no se despliega en producción.

**Decisión que permite tomar:** si el quality gate falla (calificación de seguridad menor a A, cobertura o duplicación fuera de umbral), el cambio no se considera listo para entrega y se corrige antes de aprobarlo. Como buena práctica de seguridad, las acciones de terceros del workflow de Sonar están fijadas por hash de commit.

**Alcance de la cobertura:** JaCoCo solo mide código Java, así que la carpeta `scripts/` (el script de auditoría en PowerShell) se excluye únicamente de la métrica de cobertura con `sonar.coverage.exclusions=scripts/**`. Sonar sigue analizando ese script en busca de bugs y vulnerabilidades.

### 6.6 Observabilidad: métricas, logs y alertas

El microservicio expone métricas con Spring Boot Actuator y Micrometer en `/actuator/prometheus` (solo se exponen `health`, `info` y `prometheus`), y escribe sus logs en formato JSON por consola. El stack de observabilidad está en la carpeta `monitoring/`:

| Herramienta | Uso |
|---|---|
| Prometheus | Recolecta cada 15 segundos las métricas de `ms-productos` y evalúa las alertas |
| Grafana | Dashboard `ms-productos.json`, cargado automáticamente (aprovisionamiento por archivos) con métricas y logs |
| Loki + Alloy | Recolectan los logs del contenedor para verlos en Grafana |

**Alertas definidas** (`monitoring/alert.rules.yml`):

| Alerta | Condición | Decisión que habilita |
|---|---|---|
| `ServicioCaido` | `up == 0` durante 1 minuto | Revisar el pod y los logs; si persiste, revertir al despliegue anterior |
| `ErroresServidorAltos` | Más del 5% de las respuestas son 5xx durante 2 minutos | Revisar los logs de errores; detener la promoción a `main` |
| `MemoriaHeapAlta` | Heap de la JVM sobre el 85% durante 5 minutos | Ajustar los límites de memoria del `Deployment` |

**Dashboard:** muestra errores 5xx por segundo, uso de CPU, memoria heap, disponibilidad y los logs del servicio. 

**Alcance del monitoreo:** el stack de observabilidad está configurado y probado localmente mediante Docker Compose, utilizando los archivos de `monitoring/`. En Kubernetes, las métricas las recolecta el Prometheus de Istio que instala el pipeline (ver 6.3); Grafana y Loki se usan en el entorno local. La clave del usuario administrador de Grafana no tiene valor por defecto: `GRAFANA_ADMIN_PASSWORD` es obligatoria en el `.env` y Docker Compose se detiene si falta.

**AWS CloudWatch:** no se implementó porque requiere una cuenta de AWS con créditos que el equipo no tiene; el docente autorizó omitirlo. Las métricas se cubren con Prometheus (de Istio y local) y Grafana.

**Validación local:** se comprobó que Prometheus recolecta métricas de `ms-productos`, que Grafana carga el dashboard y que es posible consultar los logs mediante Loki y Alloy.

### 6.7 Cómo se integra cada herramienta y qué decisión permite tomar

| Herramienta | Dónde se integra | Decisión que permite |
|---|---|---|
| Snyk (`security`) | Job del CI en cada push y Pull Request | Si hay vulnerabilidades altas o críticas sin justificar en `.snyk`, no se publica ni se despliega la imagen |
| JaCoCo (`test`) | Job del CI; mínimo de 80% de líneas | Si la cobertura baja del mínimo, el job falla y no hay merge ni despliegue |
| SonarQube Cloud (`sonar-scan`) | Workflow `sonar.yml` en cada Pull Request y push a `main` | Si el quality gate falla, el Pull Request no se puede mergear a `main` y no llega a producción |
| Auditoría (`audit`) | Job del CI con `scripts/audit-repository.ps1` | Si un control de cumplimiento falla, no se publica ni se despliega la imagen |
| Kubernetes (`deploy-staging`, `deploy-production`) | Kind efímero dentro de GitHub Actions y despliegue local independiente | Si los pods no quedan listos o la prueba de humo falla, el job falla |
| Istio | Sidecar en cada pod de `ms-productos`, gateway de entrada, mTLS y reglas de tráfico | Si una réplica responde errores seguidos, sale del balanceo; las métricas por código de respuesta muestran si el servicio se degrada |
| Pruebas de aceptación | Job `deploy-staging`, a través del gateway de Istio | Si un criterio falla, no se despliega en producción |
| Environment `production` | Revisores obligatorios en GitHub | Ningún despliegue a producción ocurre sin la aprobación de un integrante |
| Prometheus y alertas | Stack local de observabilidad mediante Docker Compose; recolecta métricas de `/actuator/prometheus` | Si el servicio cae o aumentan los errores 5xx, se investiga y se toman medidas correctivas. |
| Grafana y Loki | Dashboard y logs | Si la memoria o la CPU suben de forma sostenida, se ajustan los límites del `Deployment` |
| Trivy (`docker-build`) | Job del CI sobre la imagen construida | Si la imagen tiene una vulnerabilidad crítica sin aceptar en `.trivyignore`, no se publica |
| gitleaks (`secrets-scan`) | Job del CI sobre todo el historial | Si aparece un secreto no aceptado en `.gitleaksignore`, no se publica ni se despliega |
| HPA | `k8s/04-hpa.yaml` | Si la CPU supera el 70% de forma sostenida, se agregan réplicas (hasta 4) sin intervención manual |

## 7. Pruebas unitarias y reporte HTML

El proyecto tiene 44 pruebas, con esta lista: ProductoControllerTest: 6, ProductoServiceTest: 8, MsProductosApplicationTests: 1, GlobalExceptionHandlerTest: 9, JwtServiceTest: 9, JwtAuthFilterTest: 5 y UserClientTest: 6. Se ejecutan con JDK 21:

```
mvnw.cmd clean test
```

El reporte de cobertura queda en target/site/jacoco/index.html

**Pruebas dentro del contenedor:** el Dockerfile tiene una etapa `test` que ejecuta `mvn test` (incluida la cobertura mínima de JaCoCo) dentro de la imagen de Maven. El job `docker-build` la construye antes que la imagen final, así que las pruebas se ejecutan en el mismo entorno en que se compila la aplicación. Para correrlas localmente:

```
docker build --target test .
```

La imagen final no incluye esta etapa: solo lleva el JRE y el `.jar`.

Para generar el reporte HTML localmente:

```
mvnw.cmd clean test org.apache.maven.plugins:maven-surefire-report-plugin:3.5.2:report-only
```

Queda en `target/reports/surefire.html`. En GitHub, el reporte se descarga desde la pestaña 
**Actions**, en la sección **Artifacts** de cada ejecución (`reporte-pruebas-html`).

## 8. Imagen en ghcr.io

El pipeline publica la imagen en GitHub Container Registry:

```
docker pull ghcr.io/fakiier/devops_007d_ols:develop
```

**Por qué GitHub Container Registry y no Docker Hub:** la pauta menciona Docker Hub, pero el equipo no tiene cuenta. GHCR cumple el mismo rol (registro de imágenes públicas) con ventajas para este proyecto: se autentica con el `GITHUB_TOKEN` del propio workflow, sin guardar credenciales externas como secretos; la imagen queda asociada al repositorio y a cada commit; y los permisos se controlan desde el mismo workflow (`packages: write` solo en el job `push-ghcr`). Publicar también en Docker Hub solo requeriría agregar `docker/login-action` con un token de Docker Hub guardado en los secrets.

## 9. Declaración de Uso de Inteligencia Artificial

**Herramientas utilizadas:** Claude (Anthropic) y ChatGPT (OpenAI).

**En qué se usaron:**

- **Evaluación 1 (etapa anterior):** apoyo para comprender conceptos de Git/GitFlow y GitHub Actions, resolver errores de configuración del pipeline, configurar Docker Compose, las pruebas con reporte HTML, la publicación en GHCR y la estructura inicial del README.
- **Evaluación 2:** apoyo en la revisión de la rúbrica, configuración del análisis de seguridad con Snyk, Dependabot, controles de calidad y diagnóstico de errores del pipeline.
- **Evaluación 3:** apoyo en la configuración y revisión de manifiestos de Kubernetes (`k8s/`), instalación y uso de Kind, validación del despliegue local, diagnóstico de errores de GitHub Actions y Kubernetes, revisión de la observabilidad con Prometheus, Grafana, Loki y Alloy, y redacción y corrección de secciones del README.

- **Evaluación Final Transversal:** apoyo en la revisión de la pauta, en la configuración de réplicas, HPA y probes de Kubernetes, en el escaneo de la imagen con Trivy y de secretos con gitleaks, en la externalización de la clave JWT, en la configuración de Istio y de las pruebas de aceptación, en la etapa de pruebas dentro del contenedor, en la ampliación del script de auditoría, en el diagnóstico de errores de GitHub Actions, Snyk y SonarQube Cloud, y en la redacción de secciones del README.

**Cómo se validó:** las sugerencias entregadas por estas herramientas fueron revisadas por los integrantes del equipo. Los comandos y configuraciones se probaron en el entorno local y los resultados se contrastaron con las ejecuciones de GitHub Actions. Las decisiones técnicas, la implementación final y las justificaciones de las excepciones de seguridad fueron responsabilidad del equipo.

**Lo que no se hizo con IA:** las conclusiones y las reflexiones individuales de la sección 10 fueron redactadas por cada integrante sin apoyo de IA.

**Referencia de citación:** el uso de herramientas de IA se declara siguiendo la guía de la biblioteca de Duoc UC: https://bibliotecas.duoc.cl/ia

## 10. Reflexiones Individuales

**Javier Romero:**  
Como reflexión yo diría que los contenidos vistos en esta unidad son de vital importancia en nuestros futuros trabajos, en esta unidad se puso algo más complejo, tuve varios problemas con el código ya que era uno de un ramo anterior que no estaba al 100%, tuve que ir editando sobre la marcha e ir entendiendo lo que requería esta nueva tecnología, a fin de cuentas son cosas básicas que se ocuparán día a día, por lo que aprenderlas sin dudas ayuda a que nuestra formación como futuros profesionales sea aún más completa.
Con el tiempo me he podido dar cuenta que GitHub es más complejo de lo que esperaba y que tiene más herramientas por lo que claro, a futuro será una herramienta que será vital a la hora de poder trabajar, ya que el automatizar tareas será algo muy importante.
Sobre el tema IA, está claro que hoy en día tenemos que aprender a convivir con ella ya que es una nueva tecnología que llegó para quedarse, pero no por eso nos tenemos que dejar llevar por ella y dejar que haga todo por nosotros, es por ello que en nuestro trabajo se utilizó principalmente como una guía y consultor de errores dejando las decisiones más importantes para el factor humano, o sea, nosotros.


**Catalina Campos:**  
Personalmente, creo que uno de los mayores aprendizajes de esta evaluación y el proceso que conlleva es que al tener un orden en los trabajos, se puede ser mucho mas eficiente. Cada uno por su lado y cuando ya tenemos casi todo hecho, juntarlo no es tan difícil y tampoco vamos sobre escribiendo lo que nuestro compañero hace. Además que tener todo detallado ayuda mucho a la hora de poder comprender de mejor manera el trabajo hecho.
Tambien en el pull request hace que tengamos al otro para apoyarnos y que tambien vea y revise lo que estamos haciendo, y pueda quiza ver errores o detalles donde yo no los vi. 
Y sobre el uso de la ia, no esta del todo erroneo utilizarla, siempre y cuando sea para apoyarnos y no hacer solo copia y pega, porque no aprenderiamos nada de esa manera.
En la Evaluación 2 encuentro que fue mas complicado que la primera, sobre todo el ejecutar los test y lo del Snyk que no lo llegue a entender bien, los trabajos mas que nada tuvimos que seguir un paso a paso viendo las clases y tratando de comprender de mejor manera como funcionan los elementos.
