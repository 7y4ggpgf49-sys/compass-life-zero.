FROM node:22-bookworm-slim
WORKDIR /app
COPY package.json ./
RUN npm install --omit=dev --ignore-scripts && npm cache clean --force
COPY *.mjs bank-connect.html ./
RUN mkdir -p /app/private && chown -R node:node /app
USER node
ENV HOST=0.0.0.0 PORT=8787 STATE_FILE=/app/private/compass.enc CLOUD_DB_FILE=/app/private/vault.sqlite
EXPOSE 8787
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s CMD node -e "fetch('http://127.0.0.1:8787/health').then(r=>{if(!r.ok)process.exit(1)}).catch(()=>process.exit(1))"
CMD ["node","server.mjs"]
