# Mlflow para el uso en machine learning

Mlflow es un logger que permite guardar tanto los modelos entrenados, la información del modelo durante el entrenamiento y las métricas obtenidas para compararse con otros modelos.

En este repositorio se verá la inicialización de la herramienta mlflow, apoyada con postgresql para guardar la información de los modelos y rustfs como alternativa a AWS bucket.

## Inicialización

En este punto se inicializan las variables de entorno y los contenedores.

### Iniciar variables de entorno

En este apartado se inicializan las variables de entorno.
Para ello se tiene un archivo `.env.example` para usarse como ejemplo. Se tiene que copiar a la raíz del repositorio y nombrarlo como `.env`.

Usar este comando para ello:

```bash
cp .env.example .env
```

Si se quiere modificar en profundidad para ponerlo en un abajo mencionaré la razón y uso de cada variable.

Para un despliegue rápido para pruebas no es necesario modificar el archivo `.env`.

#### Variables de entorno

- PostgreSQL
  - POSTGRES_USER: usuario de la base de datos de mlflow
  - POSTGRES_PASSWORD: contraseña del usuario.
  - POSTGRES_DB:Nombre de la base de datos que postgresql cra
  - PGPORT: puerto de postgresql. Dejarlo por defecto en 5432.
- S3 Credentials
  - AWS_ACCESS_KEY_ID: Usuario para autentificarse en AWS o Rufus. En Rufus se configura. En AWS te dan el usuario.
  - AWS_SECRET_ACCESS_KEY: Contraseña para autentificarse en AWS o Rufus. En Rufus se configura. En AWS te dan la contraseña.
  - AWS_DEFAULT_REGION: Region del bucket. En Rufus puede ser cualquiera. En AWS determina latencia y costos. Dejar por defecto us-east-1.
- RustFS
  - RUSTFS_CONSOLE_ENABLE: permite acceder a la consola web de rufus.
  - S3_BUCKET: nombre del bucket raíz donde mlflow guardará artefactos. Create-bucket lo usa para crearlo al inicio y Mlflow para saber dónde escribir los datos de artefactos.
- MLflow
  - MLFLOW_VERSION: Versión de la imagen de Mlflow para usar
  - MLFLOW_HOST: Interfaz en la que escucha el servidor. `0.0.0.0` es seleccionar todas las inferfaces para que docker pueda exponer el puerto hacia tu máquina. Poner `127.0.0.1` solo sería accesible desde dentro del contenedor.
  - MLFLOW_PORT: Puerto del servidor. Mlflow utiliza `5000` por defecto.
  - MLFLOW_SERVER_CORS_ALLOWED_ORIGINS: IP para acceder desde fuera del localhost. No es necesario si solo se hará de manera local en una sola computadora. Asignar una IP estática a la computadora y colocar la IP estática de la computadora
  - MLFLOW_BACKEND_STORE_URI: No modificar. Es lo que permite conectarse a postgresql desde Mlflow
  - MLFLOW_ARTIFACTS_DESTINATION: No modificar. Es lo que permite conectarse al bucket AWS o a RustFS
  - MLFLOW_S3_ENDPOINT_URL: dónde está el servidor S3 (para RustFS, que tiene el nombre del servidor `storage` está en la URL `storage:9000`).

  ### Inicializar contenedor
  
  Ejecutar el script `ìnit.sh` mediante el siguiente comando:

  ```bash
  ./init.sh
  ```

  Este comando hará lo siguiente:
  - Inicializará las carpetas pgdata y storage-data
  - iniciará los contenedores
  
  Esto se hace así porque los contenedores crean las carpetas como `root` y RustFS ocupa permisos para escribir, algo que no es posible cuando no tiene permisos de root.

  Para más información, ver los siguientes documentos que explican más detalles:

  - [README hecho por Claude AI](README-AI-Claude.md)
  - [README del repositorio oficial](README-Repo-Oficial.md)
  