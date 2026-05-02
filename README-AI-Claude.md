# 🧪 MLflow Stack — Docker Compose

Stack completo de MLflow con almacenamiento S3-compatible (RustFS) y base de datos PostgreSQL, listo para experimentos de Machine Learning en entornos locales o de desarrollo.

---

## 📐 Arquitectura

```
┌─────────────────────────────────────────────────────┐
│                   mlflow-network                    │
│                                                     │
│  ┌──────────┐    ┌──────────┐    ┌───────────────┐  │
│  │ postgres │    │ storage  │    │    mlflow     │  │
│  │  :5432   │◄───│  :9000   │◄───│    :5000      │  │
│  │ (pgdata) │    │ (RustFS) │    │  (servidor)   │  │
│  └──────────┘    └──────────┘    └───────────────┘  │
│                       ▲                             │
│               ┌───────────────┐                     │
│               │ create-bucket │ (init, run-once)    │
│               └───────────────┘                     │
└─────────────────────────────────────────────────────┘
```

### Servicios

| Servicio | Imagen | Puerto(s) | Rol |
|---|---|---|---|
| `postgres` | `postgres:15` | `${PGPORT}` | Backend de metadatos de MLflow |
| `storage` | `rustfs/rustfs:1.0.0-alpha.83` | `9000`, `9001` | Almacenamiento de artefactos (S3-compatible) |
| `create-bucket` | `amazon/aws-cli:2.33.25` | — | Inicialización del bucket S3 (se ejecuta una sola vez) |
| `mlflow` | `ghcr.io/mlflow/mlflow:${MLFLOW_VERSION}` | `${MLFLOW_PORT}` | Servidor MLflow (tracking + artifacts) |

---

## ⚙️ Requisitos previos

- [Docker](https://docs.docker.com/get-docker/) >= 24
- [Docker Compose](https://docs.docker.com/compose/) >= 2.20
- Archivo `.env` configurado (ver sección siguiente)

---

## 🔧 Variables de entorno (`.env`)

Crea un archivo `.env` en la raíz del proyecto con el siguiente contenido:

```env
# ── PostgreSQL ──────────────────────────────────────
POSTGRES_USER=mlflow
POSTGRES_PASSWORD=mlflow_secret
POSTGRES_DB=mlflow_db
PGPORT=5432

# ── RustFS / S3 ─────────────────────────────────────
AWS_ACCESS_KEY_ID=s3admin
AWS_SECRET_ACCESS_KEY=s3admin
AWS_DEFAULT_REGION=us-east-1
MLFLOW_S3_ENDPOINT_URL=http://storage:9000
S3_BUCKET=mlflow-artifacts

# ── MLflow ──────────────────────────────────────────
MLFLOW_VERSION=v2.13.0
MLFLOW_HOST=0.0.0.0
MLFLOW_PORT=5000
MLFLOW_BACKEND_STORE_URI=postgresql+psycopg2://${POSTGRES_USER}:${POSTGRES_PASSWORD}@postgres:${PGPORT}/${POSTGRES_DB}
MLFLOW_ARTIFACTS_DESTINATION=s3://${S3_BUCKET}

# ── CORS ────────────────────────────────────────────
# Origen desde donde accederás a la UI de MLflow (tu IP local + puerto)
MLFLOW_CORS_ALLOWED_ORIGINS=http://192.168.1.11:5000

# ── RustFS console (opcional) ────────────────────────
RUSTFS_CONSOLE_ENABLE=true
```

> **Nota de seguridad:** No subas el archivo `.env` a tu repositorio. Agrégalo a `.gitignore`.

---

## 🚀 Inicio rápido

```bash
# 1. Clona el repositorio
git clone <tu-repo>
cd <tu-repo>

# 2. Crea y configura el archivo de variables
cp .env.example .env   # edita los valores según tu entorno

# 3. Levanta el stack
docker compose up -d

# 4. Verifica que todos los servicios estén sanos
docker compose ps
```

Una vez iniciado, los servicios estarán disponibles en:

| Servicio | URL |
|---|---|
| MLflow UI | `http://localhost:5000` |
| RustFS Console | `http://localhost:9001` |
| PostgreSQL | `localhost:${PGPORT}` |

---

## 📦 Detalle de servicios

### `postgres`

Base de datos relacional que MLflow usa como **backend store** para guardar experimentos, runs, parámetros y métricas.

- Los datos persisten en el volumen local `./pgdata`.
- Tiene un healthcheck con `pg_isready`; el servidor MLflow no arranca hasta que PostgreSQL esté listo.

---

### `storage` (RustFS) — ¿Por qué S3?

#### El problema que resuelve

Cuando entrenas un modelo con MLflow, necesitas guardar dos tipos de cosas:

```
┌─────────────────────────────────────────────────────────────┐
│  Experimento "Clasificador de spam"                         │
│                                                             │
│  Metadatos  →  PostgreSQL         Artefactos  →  S3         │
│  ─────────────────────────────    ──────────────────────    │
│  • accuracy: 0.94                 • model.pkl  (200 MB)     │
│  • loss: 0.12                     • confusion_matrix.png    │
│  • learning_rate: 0.001           • feature_importance.csv  │
│  • epoch: 50                      • tokenizer/              │
└─────────────────────────────────────────────────────────────┘
```

Los metadatos son pequeños y van bien en una base de datos relacional. Los artefactos son archivos grandes y binarios — una base de datos relacional no es buena opción para eso. Para eso existe el almacenamiento de objetos, y el estándar de facto en la industria es la API de **AWS S3**.

#### ¿Por qué "S3-compatible" y no S3 real?

AWS S3 es un servicio de pago en la nube. Para desarrollo local, se usan servidores que implementan exactamente la misma API (los mismos comandos, las mismas URLs, el mismo protocolo) pero corren en tu propia máquina. Este stack usa **RustFS**, un servidor de objetos compatible con S3 escrito en Rust.

```
Producción:  MLflow ──► AWS S3       (nube, de pago)
Desarrollo:  MLflow ──► RustFS       (local, gratis)
                        ↕
              misma API, mismo código, distinto destino
```

El gran beneficio: el código que escribe y lee artefactos en MLflow **no cambia** entre desarrollo y producción, solo cambia la variable `MLFLOW_S3_ENDPOINT_URL`.

#### Credenciales "falsas" (`s3admin` / `s3admin`)

AWS S3 real requiere credenciales válidas de una cuenta de AWS. RustFS también necesita credenciales, pero tú las defines libremente — son solo un usuario y contraseña que configuraste tú mismo en el servidor. Por eso en el `.env` ves valores como `s3admin`. En producción con AWS real, aquí irían tus credenciales de IAM.

---

### `create-bucket` — ¿Qué es un bucket y por qué crearlo aparte?

#### ¿Qué es un bucket?

En S3, un **bucket** es el contenedor raíz donde viven los archivos. Puedes pensarlo como una carpeta de primer nivel que debe existir antes de poder guardar cualquier cosa dentro.

```
RustFS (tu S3 local)
└── mlflow-artifacts/          ← bucket (definido en S3_BUCKET)
    ├── 1/                     ← experimento 1
    │   └── abc123/            ← run ID
    │       ├── model.pkl
    │       └── metrics.json
    └── 2/
        └── def456/
            └── model.pkl
```

El bucket tiene que crearse **una sola vez** antes de que MLflow empiece a usarlo. Si intentas guardar un artefacto en un bucket que no existe, MLflow falla.

#### ¿Por qué es un servicio separado y no un script dentro de MLflow?

Separarlo en su propio servicio permite aprovechar el sistema de dependencias de Docker Compose:

```
storage ──(healthcheck OK)──► create-bucket ──(completed OK)──► mlflow
```

El servicio `create-bucket` usa la imagen oficial de `aws-cli` para ejecutar la lógica de inicialización y luego **termina**. Docker Compose lo marca como `completed_successfully` y esa condición es la que desbloquea el arranque de MLflow. Si el bucket ya existe (en reinicios posteriores del stack), el script lo detecta y no hace nada:

```bash
# Lo que hace create-bucket, resumido:
if bucket_exists; then
  echo "ya existe, no hago nada"
else
  aws s3api create-bucket --bucket mlflow-artifacts
fi
```

Con `restart: "no"`, Docker nunca vuelve a ejecutar este contenedor automáticamente — exactamente lo que quieres para una operación de inicialización de un solo uso.

---

### `mlflow`

Servidor MLflow que:

1. Instala `psycopg2-binary` (driver PostgreSQL) y `boto3` (cliente S3) al arrancar.
2. Levanta el servidor con `--serve-artifacts`, actuando como proxy de artefactos hacia RustFS.
3. Expone la UI y la API REST en `${MLFLOW_HOST}:${MLFLOW_PORT}`.

CORS está controlado por la variable `MLFLOW_CORS_ALLOWED_ORIGINS` en tu `.env`. Cámbiala con la IP y puerto desde donde accedes a la UI:

```env
# Ejemplo: accedes desde otra máquina en tu red local
MLFLOW_CORS_ALLOWED_ORIGINS=http://192.168.1.50:5000

# Ejemplo: accedes desde la misma máquina
MLFLOW_CORS_ALLOWED_ORIGINS=http://localhost:5000
```

---

## 🔄 Orden de arranque

```
storage ──healthcheck──► create-bucket ──completed──►
postgres ──healthcheck──►                              mlflow
```

Docker Compose respeta las dependencias declaradas con `depends_on` + `condition`, garantizando que MLflow solo arranque cuando la base de datos y el bucket estén listos.

---

## 🛑 Detener y limpiar

```bash
# Detener los servicios (conserva volúmenes)
docker compose down

# Detener y eliminar volúmenes (⚠️ borra todos los datos)
docker compose down -v

# Eliminar también las imágenes descargadas
docker compose down --rmi all
```

---

## 🐛 Solución de problemas

| Síntoma | Posible causa | Solución |
|---|---|---|
| MLflow no arranca | PostgreSQL o RustFS no están healthy | `docker compose logs postgres storage` |
| Error al crear bucket | RustFS aún no estaba listo | `docker compose restart create-bucket` |
| No se guardan artefactos | `MLFLOW_S3_ENDPOINT_URL` incorrecto | Verifica que apunte a `http://storage:9000` |
| CORS bloqueado en el browser | IP/puerto incorrecto en `MLFLOW_CORS_ALLOWED_ORIGINS` | Actualiza la variable en tu `.env` |
| `psycopg2` falla al instalar | Sin acceso a internet en el contenedor | Usa una imagen base con las dependencias ya instaladas |

---

## 📁 Estructura de archivos esperada

```
.
├── docker-compose.yml
├── .env                  # Variables de entorno (no incluir en git)
├── .env.example          # Plantilla de variables
├── pgdata/               # Datos PostgreSQL (generado automáticamente)
└── storage-data/         # Datos RustFS (generado automáticamente)
```

---

## 📝 Notas adicionales

- La red `mlflow-network` es creada automáticamente por Docker Compose; todos los servicios la comparten y se resuelven entre sí por nombre de servicio (ej. `postgres`, `storage`).
- RustFS es un reemplazo ligero de MinIO; su API es compatible con AWS S3, por lo que la configuración de boto3/aws-cli funciona sin cambios.
- El flag `MLFLOW_S3_IGNORE_TLS: "true"` desactiva la verificación TLS ya que RustFS corre en HTTP dentro de la red interna.
