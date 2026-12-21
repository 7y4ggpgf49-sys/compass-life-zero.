FROM node:22-bookworm-slim
WORKDIR /app
COPY package.json package-lock.json ./
RUN apt-get update && apt-get install -y --no-install-recommends gosu && rm -rf /var/lib/apt/lists/* && npm ci --omit=dev --ignore-scripts && npm cache clean --force
# Optional public-page browser; off by default to keep the image lightweight.
ARG INSTALL_AGENT_BROWSER=false
RUN if [ "$INSTALL_AGENT_BROWSER" = "true" ]; then apt-get update && apt-get install -y --no-install-recommends chromium && rm -rf /var/lib/apt/lists/*; fi
COPY *.mjs bank-connect.html ./
RUN mkdir -p /app/private && chown -R node:node /app
ENV HOST=0.0.0.0 PORT=8787 STATE_FILE=/app/private/compass.enc CLOUD_DB_FILE=/app/private/vault.sqlite
EXPOSE 8787
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s CMD node -e "fetch('http://127.0.0.1:8787/health').then(r=>{if(!r.ok)process.exit(1)}).catch(()=>process.exit(1))"
ENTRYPOINT ["/bin/sh","-c","mkdir -p /app/private && chown node:node /app/private && chmod 700 /app/private && exec gosu node node server.mjs"]
