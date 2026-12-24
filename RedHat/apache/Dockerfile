FROM httpd:2.4-alpine

# Enable TLS modules in the upstream image.
RUN sed -i \
    -e 's/^#\(LoadModule ssl_module .*\)/\1/' \
    -e 's/^#\(LoadModule socache_shmcb_module .*\)/\1/' \
    /usr/local/apache2/conf/httpd.conf \
    && printf '\nInclude conf/extra/control-lab-ssl.conf\n' >> /usr/local/apache2/conf/httpd.conf

COPY control-lab-ssl.conf /usr/local/apache2/conf/extra/control-lab-ssl.conf
COPY html/index.html /usr/local/apache2/htdocs/index.html

EXPOSE 443
