FROM nginx:1.27.5-alpine

LABEL org.opencontainers.image.title="profile-homepage" \
      org.opencontainers.image.description="A static personal homepage served by Nginx"

ENV APP_ENV=production

COPY index.html /usr/share/nginx/html/index.html

EXPOSE 80

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1/ || exit 1

CMD ["nginx", "-g", "daemon off;"]
