FROM nginx:1.27.5

RUN echo '<h1>My Private Nginx Image - Version 1</h1>' > /usr/share/nginx/html/index.html

EXPOSE 80