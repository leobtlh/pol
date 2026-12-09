# Serveur de Pol (API + agent vocal) : une image, deux services dans compose.yaml.
# Construit depuis la racine du dépôt ; l'app Flutter doit être compilée avant (flutter build web).
FROM python:3.14-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /opt/pol/server
COPY server/pyproject.toml ./
COPY server/pol ./pol
# Les dépendances seulement : le code est lu depuis /opt/pol/server, pour que l'API trouve l'app à côté.
RUN pip install --no-cache-dir . && pip uninstall -y pol-server
COPY app/build/web /opt/pol/app/build/web
