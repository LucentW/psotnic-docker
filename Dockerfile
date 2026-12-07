FROM debian:stable-slim AS build
RUN apt-get update && apt-get install -y --no-install-recommends \
    git ca-certificates make g++ perl gawk libssl-dev
RUN git clone --depth 1 https://github.com/psotnic/psotnic /src
WORKDIR /src
ENV PERL5LIB=.
# bug upstream: con SSL compilato fa FD_SET(fd 0) anche senza ssl_listen -> spin al 100% con stdin=/dev/null
RUN sed -i "s|FD_SET(net.ssl_listenfd, &rfd);|if(net.ssl_listenfd) FD_SET(net.ssl_listenfd, \&rfd);|" main.cpp && grep -c "if(net.ssl_listenfd) FD_SET" main.cpp
# codice pre-C++11: header e -fpermissive per g++ moderno
RUN ./configure --with-ssl --cc-options="-fpermissive -w -include cstdint -include cstring -include sys/types.h -include sys/stat.h -include ctime -include unistd.h" \
 && make dynamic && ldd bin/psotnic

FROM debian:stable-slim
RUN apt-get update && apt-get install -y --no-install-recommends libssl3 libstdc++6 && rm -rf /var/lib/apt/lists/* \
    && useradd -m -d /data psotnic
COPY --from=build /src/bin/psotnic /usr/local/bin/psotnic
COPY entrypoint.sh provision.sh /usr/local/bin/
USER psotnic
WORKDIR /data
VOLUME /data
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
