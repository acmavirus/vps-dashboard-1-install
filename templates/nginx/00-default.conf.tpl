server {
    listen 80 default_server;
    listen [::]:80 default_server;

    server_name _;
    server_tokens off;
    charset utf-8;

    root __DEFAULT_WEBROOT__;
    index index.html;

    location ~ /\.(?!well-known) {
        deny all;
        access_log off;
        log_not_found off;
    }

    location / {
        try_files $uri $uri/ =404;
    }

    access_log __NGINX_LOG_DIR__/default_access.log;
    error_log __NGINX_LOG_DIR__/default_error.log;
}

server {
    listen 443 ssl default_server;
    listen [::]:443 ssl default_server;

    server_name _;
    server_tokens off;
    charset utf-8;

    ssl_certificate __DEFAULT_SSL_CERT__;
    ssl_certificate_key __DEFAULT_SSL_KEY__;
    ssl_protocols TLSv1.2 TLSv1.3;

    root __DEFAULT_WEBROOT__;
    index index.html;

    location ~ /\.(?!well-known) {
        deny all;
        access_log off;
        log_not_found off;
    }

    location / {
        try_files $uri $uri/ =404;
    }

    access_log __NGINX_LOG_DIR__/default_access.log;
    error_log __NGINX_LOG_DIR__/default_error.log;
}
