# 기회를 IT-DA 서버 이미지 (gunicorn + WhiteNoise)
#   DB(MariaDB)와 업로드 파일(media/)은 이미지 밖: k8s/axicommunity.yaml 참고

# 1) mysqlclient 는 C 확장이라 컴파일러가 필요하다 → 이 단계에서만 쓰고 버린다
FROM python:3.14-slim AS build
RUN apt-get update \
 && apt-get install -y --no-install-recommends build-essential default-libmysqlclient-dev pkg-config \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /w
COPY requirements.txt .
RUN pip wheel --no-cache-dir -w /wheels -r requirements.txt

# 2) 실행 이미지: 컴파일러 없이 실행에 필요한 라이브러리만
FROM python:3.14-slim
LABEL org.opencontainers.image.source=https://github.com/LEEHYEONYONG/axicommunity
RUN apt-get update \
 && apt-get install -y --no-install-recommends libmariadb3 \
 && rm -rf /var/lib/apt/lists/*
# HOME=/tmp: 컨테이너는 읽기 전용 파일시스템이라 gunicorn 제어 소켓 등은 /tmp(emptyDir)에 쓴다
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 HOME=/tmp
WORKDIR /app
COPY --from=build /wheels /wheels
RUN pip install --no-cache-dir /wheels/* && rm -rf /wheels
COPY . .
# 정적 파일을 미리 모아 둔다 (WhiteNoise 가 서비스). DB 연결은 필요 없다.
RUN SECRET_KEY=collectstatic-only DEBUG=False python manage.py collectstatic --noinput

RUN useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin axi \
 && mkdir -p /app/media && chown axi /app/media
USER axi

EXPOSE 8000
CMD ["gunicorn", "config.wsgi:application", "--bind", "0.0.0.0:8000", "--workers", "2", \
     "--access-logfile", "-", "--forwarded-allow-ips", "*"]
