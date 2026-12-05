# Nginx image for the front container. Build context is ./app
# (docker build -f app/nginx/Dockerfile app).
FROM nginx:1.27-alpine

COPY nginx/default.conf /etc/nginx/conf.d/default.conf

# nginx keeps a copy of the public folder. In the cloud the load balancer serves
# /static/* from the bucket, so this copy is only a fallback, but it is also what
# makes docker compose work on a laptop.
COPY public /var/www/html/public

EXPOSE 8080
