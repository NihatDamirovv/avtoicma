FROM node:24-bookworm-slim
WORKDIR /app
COPY package.json main.mjs push.mjs schema.sql ./
RUN mkdir /data && chown node:node /data
USER node
ENV HOST=0.0.0.0 DATA_DIR=/data PORT=8787
VOLUME /data
EXPOSE 8787
CMD ["node", "main.mjs"]