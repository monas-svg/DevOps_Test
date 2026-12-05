# Nginx front container. Build context is ./app  ->  docker build -f app/nginx/Dockerfile app
FROM nginx:1.27-alpine

COPY nginx/default.conf /etc/nginx/conf.d/default.conf

# Same docroot as the PHP container so `try_files` can find static files locally.
# In production /static/* is normally served by the bucket behind the load
# balancer, this copy is the fallback (and what makes docker compose work).
COPY public /var/www/html/public

EXPOSE 8080
