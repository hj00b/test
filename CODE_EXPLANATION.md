# 코드 설명 문서 (주석 포함)

이 문서는 생성된 모든 설정 파일과 스크립트의 상세한 설명을 제공합니다.

---

## 목차

1. [Docker 설정 파일](#1-docker-설정-파일)
2. [Jenkins Pipeline](#2-jenkins-pipeline)
3. [Nginx 설정](#3-nginx-설정)
4. [배포 스크립트](#4-배포-스크립트)
5. [환경 변수](#5-환경-변수)
6. [데이터베이스 초기화](#6-데이터베이스-초기화)
7. [Makefile](#7-makefile)

---

## 1. Docker 설정 파일

### 1.1 Backend Dockerfile (개발용)

**파일**: `docker/backend/Dockerfile.dev`

```dockerfile
# ============================================
# Backend Development Dockerfile
# 용도: 로컬 개발 환경에서 Spring Boot 실행
# 특징: Hot reload 지원, 디버깅 가능
# ============================================

# Base 이미지: Eclipse Temurin JDK 17 (OpenJDK 기반)
# JDK를 사용하는 이유: 개발 환경에서는 컴파일이 필요하기 때문
FROM eclipse-temurin:17-jdk

# 작업 디렉토리 설정
# 모든 후속 명령은 이 디렉토리에서 실행됨
WORKDIR /app

# 개발 도구 설치 (curl, vim)
# - curl: 헬스 체크 및 API 테스트용
# - vim: 컨테이너 내부에서 파일 편집용
# - apt 캐시 삭제로 이미지 크기 최소화
RUN apt-get update && apt-get install -y curl vim && rm -rf /var/lib/apt/lists/*

# Gradle wrapper와 빌드 설정 파일 먼저 복사
# 이유: 의존성 다운로드를 별도 레이어로 캐싱하기 위함
# 소스 코드가 변경되어도 의존성은 재다운로드하지 않음
COPY backend/build.gradle backend/settings.gradle backend/gradlew ./
COPY backend/gradle ./gradle

# 의존성 다운로드 (캐시 레이어)
# --no-daemon: Gradle daemon 비활성화 (컨테이너 환경에서 불필요)
# || true: 실패해도 계속 진행 (일부 의존성은 소스 코드 필요)
RUN ./gradlew dependencies --no-daemon || true

# 소스 코드 복사
# 의존성 레이어와 분리하여 코드 변경 시 빌드 속도 향상
COPY backend/src ./src

# 애플리케이션 빌드
# -x test: 테스트 제외 (빌드 속도 향상, 테스트는 CI에서 실행)
RUN ./gradlew build -x test --no-daemon

# 포트 노출
# Spring Boot 기본 포트: 8080
EXPOSE 8080

# 개발 환경으로 실행
# -Dspring.profiles.active=dev: dev 프로파일 활성화
# dev 프로파일: 로그 레벨 DEBUG, H2 콘솔 활성화 등
ENTRYPOINT ["java", "-jar", "-Dspring.profiles.active=dev", "build/libs/backend-0.0.1-SNAPSHOT.jar"]
```

---

### 1.2 Backend Dockerfile (운영용)

**파일**: `docker/backend/Dockerfile.prod`

```dockerfile
# ============================================
# Backend Production Dockerfile - Multi-stage build
# 용도: 운영 환경에서 안전하고 최적화된 이미지 실행
# 특징:
# - Multi-stage build로 이미지 크기 최소화
# - JRE만 포함 (JDK 불필요)
# - 보안 강화 (non-root user)
# ============================================

# ============================================
# Stage 1: Build (빌드 전용 스테이지)
# ============================================
FROM eclipse-temurin:17-jdk AS builder

WORKDIR /build

# Gradle wrapper 및 의존성 파일 복사
COPY backend/build.gradle backend/settings.gradle backend/gradlew ./
COPY backend/gradle ./gradle

# 의존성 다운로드 (레이어 캐싱)
RUN ./gradlew dependencies --no-daemon

# 소스 코드 복사 및 빌드
COPY backend/src ./src

# 프로덕션 빌드
# clean: 이전 빌드 결과물 제거
# -x test: 테스트는 CI 단계에서 이미 완료
RUN ./gradlew clean build -x test --no-daemon

# ============================================
# Stage 2: Runtime (실행 전용 스테이지)
# - 빌드 도구 및 소스 코드 제외
# - 오직 실행에 필요한 파일만 포함
# ============================================
FROM eclipse-temurin:17-jre-alpine

WORKDIR /app

# 보안: non-root 사용자 생성 및 전환
# Spring Boot는 root 권한 불필요
# 컨테이너 침해 시 피해 최소화
RUN addgroup -S spring && adduser -S spring -G spring
USER spring:spring

# 빌드 스테이지에서 생성된 JAR 파일만 복사
# --from=builder: builder 스테이지에서 파일 가져오기
COPY --from=builder /build/build/libs/*.jar app.jar

# Health check 설정
# 컨테이너가 정상 작동하는지 주기적으로 확인
# --interval=30s: 30초마다 체크
# --timeout=3s: 3초 이내 응답 없으면 실패
# --start-period=40s: 시작 후 40초는 유예 기간
# --retries=3: 3번 연속 실패 시 unhealthy 상태
HEALTHCHECK --interval=30s --timeout=3s --start-period=40s --retries=3 \
  CMD wget --quiet --tries=1 --spider http://localhost:8080/actuator/health || exit 1

# 포트 노출
EXPOSE 8080

# JVM 최적화 옵션
# -XX:+UseContainerSupport: 컨테이너 환경 인식
# -XX:MaxRAMPercentage=75.0: 메모리의 75%까지 사용
# -XX:+UseG1GC: G1 가비지 컬렉터 사용 (대용량 힙에 적합)
ENV JAVA_OPTS="-XX:+UseContainerSupport -XX:MaxRAMPercentage=75.0 -XX:+UseG1GC"

# 프로덕션 프로파일로 실행
# sh -c: 환경 변수 치환을 위해 쉘 실행
ENTRYPOINT ["sh", "-c", "java $JAVA_OPTS -Dspring.profiles.active=prod -jar app.jar"]
```

---

### 1.3 Frontend Dockerfile (개발용)

**파일**: `docker/frontend/Dockerfile.dev`

```dockerfile
# ============================================
# Frontend Development Dockerfile
# 용도: React 개발 서버 실행 (Hot Reload)
# 특징: 코드 변경 시 자동 새로고침
# ============================================

# Node.js 18 Alpine (경량 이미지)
FROM node:18-alpine

WORKDIR /app

# package.json과 package-lock.json 먼저 복사
# 이유: npm install을 별도 레이어로 캐싱
# 소스 코드가 변경되어도 의존성은 재설치하지 않음
COPY frontend/package*.json ./

# 의존성 설치
# npm install: devDependencies 포함 설치 (개발 환경)
RUN npm install

# 소스 코드 복사
COPY frontend/ ./

# 개발 서버 포트 노출
# React CRA 기본 포트: 3000
EXPOSE 3000

# React 개발 서버 실행
# npm start: webpack-dev-server 실행 (Hot Module Replacement)
CMD ["npm", "start"]
```

---

### 1.4 Frontend Dockerfile (운영용)

**파일**: `docker/frontend/Dockerfile.prod`

```dockerfile
# ============================================
# Frontend Production Dockerfile - Multi-stage build
# 용도: 정적 파일로 빌드하고 Nginx로 서빙
# 특징:
# - Stage 1: React 빌드
# - Stage 2: Nginx로 서빙
# - 이미지 크기 최소화
# ============================================

# ============================================
# Stage 1: Build (React 빌드)
# ============================================
FROM node:18-alpine AS builder

WORKDIR /build

# package 파일 복사
COPY frontend/package*.json ./

# 프로덕션 의존성만 설치
# npm ci: package-lock.json 기준으로 정확한 버전 설치
# --only=production: devDependencies 제외
# npm cache clean: npm 캐시 삭제로 이미지 크기 감소
RUN npm ci --only=production && npm cache clean --force

# 소스 코드 복사
COPY frontend/ ./

# 프로덕션 빌드
# npm run build: 최적화된 정적 파일 생성
# - 코드 압축 (minification)
# - Tree shaking (사용하지 않는 코드 제거)
# - 환경 변수 치환
RUN npm run build

# ============================================
# Stage 2: Runtime (Nginx로 서빙)
# ============================================
FROM nginx:alpine

# 커스텀 Nginx 설정 파일 복사
# Gzip 압축, 캐싱, 보안 헤더 등 설정 포함
COPY docker/frontend/nginx.conf /etc/nginx/nginx.conf

# 빌드된 정적 파일 복사
# builder 스테이지의 /build/build → Nginx의 html 디렉토리
COPY --from=builder /build/build /usr/share/nginx/html

# 보안: non-root 사용자로 실행
RUN addgroup -g 101 -S nginx && adduser -S -D -H -u 101 -h /var/cache/nginx -s /sbin/nologin -G nginx -g nginx nginx

# Health check
# wget으로 nginx가 응답하는지 확인
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD wget --quiet --tries=1 --spider http://localhost || exit 1

# HTTP 포트 노출
EXPOSE 80

# Nginx 실행 (Foreground mode)
# daemon off: Nginx를 포어그라운드로 실행 (컨테이너가 종료되지 않도록)
CMD ["nginx", "-g", "daemon off;"]
```

---

### 1.5 Docker Compose (개발 환경)

**파일**: `docker-compose.dev.yml`

```yaml
# ============================================
# Docker Compose - Development Environment
# 용도: 로컬 개발 환경 구성
# 특징:
# - Hot reload 지원
# - 개발 편의성 우선
# - 포트 직접 노출
# ============================================

version: '3.8'

services:
  # ==========================================
  # PostgreSQL Database
  # ==========================================
  postgres:
    # PostgreSQL 15 Alpine (경량 이미지)
    image: postgres:15-alpine
    container_name: dev-postgres

    # 재시작 정책: 수동 중지 전까지 항상 재시작
    restart: unless-stopped

    # 환경 변수
    # ${VAR:-default}: 환경 변수가 없으면 기본값 사용
    environment:
      POSTGRES_DB: ${DB_NAME:-appdb}
      POSTGRES_USER: ${DB_USER:-postgres}
      POSTGRES_PASSWORD: ${DB_PASSWORD:-postgres}
      # UTF-8 인코딩 설정
      POSTGRES_INITDB_ARGS: "--encoding=UTF-8 --locale=C"

    # 포트 매핑 (호스트:컨테이너)
    # 로컬에서 직접 접속 가능
    ports:
      - "5432:5432"

    # 볼륨 마운트
    # - postgres_data: 데이터 영구 저장
    # - init.sql: 초기화 스크립트 자동 실행
    volumes:
      - postgres_data:/var/lib/postgresql/data
      - ./docker/postgresql/init.sql:/docker-entrypoint-initdb.d/init.sql

    # 네트워크: 서비스 간 통신
    networks:
      - dev-network

    # Health check: PostgreSQL이 준비되었는지 확인
    # pg_isready: PostgreSQL 상태 체크 명령어
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U ${DB_USER:-postgres}"]
      interval: 10s
      timeout: 5s
      retries: 5

  # ==========================================
  # Backend Service (Spring Boot)
  # ==========================================
  backend:
    # 현재 디렉토리에서 Dockerfile.dev로 빌드
    build:
      context: .
      dockerfile: docker/backend/Dockerfile.dev
    container_name: dev-backend
    restart: unless-stopped

    # 의존성: PostgreSQL이 healthy 상태일 때만 시작
    depends_on:
      postgres:
        condition: service_healthy

    # Spring Boot 환경 변수
    environment:
      SPRING_PROFILES_ACTIVE: dev
      # jdbc:postgresql://호스트:포트/데이터베이스
      SPRING_DATASOURCE_URL: jdbc:postgresql://postgres:5432/${DB_NAME:-appdb}
      SPRING_DATASOURCE_USERNAME: ${DB_USER:-postgres}
      SPRING_DATASOURCE_PASSWORD: ${DB_PASSWORD:-postgres}
      SERVER_PORT: 8080

    # 포트 노출
    ports:
      - "8080:8080"

    # 볼륨 마운트
    # - 소스 코드 실시간 동기화 (Hot reload)
    # - Gradle 캐시 저장
    volumes:
      - ./backend/src:/app/src
      - backend_cache:/root/.gradle

    networks:
      - dev-network

    # Health check: Spring Boot Actuator 사용
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:8080/actuator/health"]
      interval: 30s
      timeout: 10s
      retries: 3
      start_period: 40s  # 시작 후 40초는 유예

  # ==========================================
  # Frontend Service (React)
  # ==========================================
  frontend:
    build:
      context: .
      dockerfile: docker/frontend/Dockerfile.dev
    container_name: dev-frontend
    restart: unless-stopped

    # Backend가 먼저 시작되도록 설정
    depends_on:
      - backend

    # React 환경 변수
    environment:
      # Backend API URL
      REACT_APP_API_URL: ${REACT_APP_API_URL:-http://localhost:8080}
      REACT_APP_ENV: development

      # Hot reload 설정 (Windows에서 필요)
      # CHOKIDAR: 파일 변경 감지
      # WATCHPACK: Webpack의 파일 감시
      CHOKIDAR_USEPOLLING: "true"
      WATCHPACK_POLLING: "true"

    ports:
      - "3000:3000"

    # 볼륨 마운트
    # - src, public: 실시간 동기화
    # - node_modules: 호스트와 격리 (컨테이너 내부 것 사용)
    volumes:
      - ./frontend/src:/app/src
      - ./frontend/public:/app/public
      - /app/node_modules  # 익명 볼륨으로 보호

    networks:
      - dev-network

    # 표준 입출력 연결 (React 개발 서버 제어)
    stdin_open: true
    tty: true

  # ==========================================
  # Nginx Reverse Proxy (개발 환경용 - 선택사항)
  # ==========================================
  nginx:
    image: nginx:alpine
    container_name: dev-nginx
    restart: unless-stopped

    depends_on:
      - backend
      - frontend

    # HTTP 포트만 노출 (개발 환경에서는 HTTPS 불필요)
    ports:
      - "80:80"

    # Nginx 설정 파일 마운트
    volumes:
      - ./nginx/conf.d:/etc/nginx/conf.d
      - ./docker/nginx/nginx.dev.conf:/etc/nginx/nginx.conf

    networks:
      - dev-network

  # ==========================================
  # Redis (캐싱용 - 선택사항)
  # ==========================================
  redis:
    image: redis:7-alpine
    container_name: dev-redis
    restart: unless-stopped

    ports:
      - "6379:6379"

    # Redis 데이터 영구 저장
    volumes:
      - redis_data:/data

    networks:
      - dev-network

    # AOF(Append Only File) 활성화: 데이터 영속성
    command: redis-server --appendonly yes

    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 10s
      timeout: 3s
      retries: 3

# ==========================================
# Networks
# ==========================================
networks:
  dev-network:
    # Bridge 네트워크: 컨테이너 간 통신
    driver: bridge

# ==========================================
# Volumes
# ==========================================
volumes:
  # PostgreSQL 데이터 영구 저장
  postgres_data:
    driver: local

  # Gradle 캐시 (빌드 속도 향상)
  backend_cache:
    driver: local

  # Redis 데이터
  redis_data:
    driver: local
```

---

### 1.6 Docker Compose (운영 환경 - Blue)

**파일**: `docker-compose.prod.yml`

```yaml
# ============================================
# Docker Compose - Production Environment (Blue)
# 용도: 운영 환경 Blue 서버
# 특징:
# - 리소스 제한
# - 로깅 설정
# - 보안 강화
# ============================================

version: '3.8'

services:
  # ==========================================
  # PostgreSQL Database (Production)
  # ==========================================
  postgres:
    image: postgres:15-alpine
    container_name: prod-postgres

    # 항상 재시작 (운영 환경)
    restart: always

    environment:
      # 환경 변수는 반드시 설정 필요 (기본값 없음)
      POSTGRES_DB: ${DB_NAME}
      POSTGRES_USER: ${DB_USER}
      POSTGRES_PASSWORD: ${DB_PASSWORD}
      POSTGRES_INITDB_ARGS: "--encoding=UTF-8 --locale=C"

    ports:
      - "5432:5432"

    volumes:
      # 프로덕션 데이터 볼륨
      - postgres_prod_data:/var/lib/postgresql/data
      # 백업 디렉토리
      - ./backups/postgres:/backups

    networks:
      - prod-network

    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U ${DB_USER}"]
      interval: 30s
      timeout: 10s
      retries: 5

    # ==========================================
    # 리소스 제한 (Docker Swarm/Compose v3 형식)
    # ==========================================
    deploy:
      resources:
        # 최대 사용 가능 리소스
        limits:
          cpus: '1'       # 1 CPU 코어
          memory: 1G      # 1GB RAM
        # 최소 보장 리소스
        reservations:
          cpus: '0.5'     # 0.5 CPU 코어
          memory: 512M    # 512MB RAM

  # ==========================================
  # Backend Service (Blue)
  # ==========================================
  backend-blue:
    # Docker Registry에서 이미지 가져오기
    # ${DOCKER_REGISTRY}: Docker Hub 또는 ECR
    # ${IMAGE_TAG}: Git commit SHA 또는 버전 태그
    image: ${DOCKER_REGISTRY}/backend:${IMAGE_TAG:-latest}
    container_name: prod-backend-blue
    restart: always

    depends_on:
      postgres:
        condition: service_healthy

    environment:
      SPRING_PROFILES_ACTIVE: prod
      SPRING_DATASOURCE_URL: jdbc:postgresql://postgres:5432/${DB_NAME}
      SPRING_DATASOURCE_USERNAME: ${DB_USER}
      SPRING_DATASOURCE_PASSWORD: ${DB_PASSWORD}
      SERVER_PORT: 8080

      # JVM 튜닝 옵션
      # -Xms: 초기 힙 크기
      # -Xmx: 최대 힙 크기
      # -XX:+UseG1GC: G1 가비지 컬렉터
      JAVA_OPTS: "-Xms512m -Xmx1024m -XX:+UseG1GC"

    ports:
      - "8080:8080"

    volumes:
      # 로그 파일 저장
      - backend_logs:/app/logs
      # 설정 파일 (읽기 전용)
      - ./config:/app/config:ro

    networks:
      - prod-network

    healthcheck:
      test: ["CMD", "wget", "--quiet", "--tries=1", "--spider", "http://localhost:8080/actuator/health"]
      interval: 30s
      timeout: 10s
      retries: 3
      start_period: 60s

    # 리소스 제한
    deploy:
      resources:
        limits:
          cpus: '2'
          memory: 2G
        reservations:
          cpus: '1'
          memory: 1G

    # ==========================================
    # 로깅 설정
    # ==========================================
    logging:
      driver: "json-file"
      options:
        max-size: "10m"   # 로그 파일 최대 크기
        max-file: "3"     # 보관할 로그 파일 개수

  # ==========================================
  # Frontend Service (Blue)
  # ==========================================
  frontend-blue:
    image: ${DOCKER_REGISTRY}/frontend:${IMAGE_TAG:-latest}
    container_name: prod-frontend-blue
    restart: always

    depends_on:
      - backend-blue

    environment:
      # 프로덕션 API URL (도메인 사용)
      REACT_APP_API_URL: ${REACT_APP_API_URL}
      REACT_APP_ENV: production

    ports:
      - "3000:80"  # Nginx가 80 포트로 서빙

    networks:
      - prod-network

    healthcheck:
      test: ["CMD", "wget", "--quiet", "--tries=1", "--spider", "http://localhost/health"]
      interval: 30s
      timeout: 5s
      retries: 3
      start_period: 20s

    deploy:
      resources:
        limits:
          cpus: '1'
          memory: 512M
        reservations:
          cpus: '0.5'
          memory: 256M

    logging:
      driver: "json-file"
      options:
        max-size: "10m"
        max-file: "3"

  # ==========================================
  # Nginx Load Balancer
  # ==========================================
  nginx:
    image: nginx:alpine
    container_name: prod-nginx
    restart: always

    depends_on:
      - backend-blue
      - frontend-blue

    ports:
      - "80:80"      # HTTP
      - "443:443"    # HTTPS

    volumes:
      # Nginx 설정 파일 (읽기 전용)
      - ./nginx/conf.d:/etc/nginx/conf.d:ro
      - ./docker/nginx/nginx.prod.conf:/etc/nginx/nginx.conf:ro
      # SSL 인증서
      - ./nginx/ssl:/etc/nginx/ssl:ro
      # Nginx 로그
      - nginx_logs:/var/log/nginx

    networks:
      - prod-network

    healthcheck:
      test: ["CMD", "wget", "--quiet", "--tries=1", "--spider", "http://localhost/health"]
      interval: 30s
      timeout: 5s
      retries: 3

    logging:
      driver: "json-file"
      options:
        max-size: "10m"
        max-file: "5"

  # ==========================================
  # Redis Cache (Production)
  # ==========================================
  redis:
    image: redis:7-alpine
    container_name: prod-redis
    restart: always

    ports:
      - "6379:6379"

    volumes:
      - redis_prod_data:/data

    networks:
      - prod-network

    # Redis 보안: 비밀번호 설정
    command: redis-server --appendonly yes --requirepass ${REDIS_PASSWORD}

    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 30s
      timeout: 3s
      retries: 3

    deploy:
      resources:
        limits:
          cpus: '0.5'
          memory: 512M
        reservations:
          cpus: '0.25'
          memory: 256M

# ==========================================
# Networks
# ==========================================
networks:
  prod-network:
    driver: bridge
    # 서브넷 지정 (선택사항)
    ipam:
      config:
        - subnet: 172.20.0.0/16

# ==========================================
# Volumes (Named Volumes)
# ==========================================
volumes:
  postgres_prod_data:
    driver: local
  backend_logs:
    driver: local
  nginx_logs:
    driver: local
  redis_prod_data:
    driver: local
```

---

## 2. Jenkins Pipeline

### 2.1 Backend Jenkins Pipeline

**파일**: `jenkins/Jenkinsfile.backend`

```groovy
// ============================================
// Jenkins Pipeline - Backend CI/CD
// 용도: 백엔드 빌드, 테스트, 배포 자동화
// 특징:
// - 브랜치별 배포 전략 (develop → DEV, main → PROD)
// - 보안 스캔
// - Blue-Green 배포
// ============================================

pipeline {
    // 어떤 Jenkins agent에서든 실행 가능
    agent any

    // ============================================
    // 환경 변수 설정
    // ============================================
    environment {
        // Docker Registry URL (Jenkins Credentials에서 가져옴)
        DOCKER_REGISTRY = credentials('docker-registry-url')
        DOCKER_CREDENTIALS = credentials('docker-hub-credentials')

        // 이미지 정보
        IMAGE_NAME = 'backend'
        // Git 커밋 해시의 앞 7자리를 태그로 사용
        IMAGE_TAG = "${env.GIT_COMMIT.take(7)}"
        FULL_IMAGE_NAME = "${DOCKER_REGISTRY}/${IMAGE_NAME}:${IMAGE_TAG}"

        // 브랜치에 따라 환경 결정
        // 삼항 연산자: main 브랜치면 prod, 아니면 dev
        DEPLOY_ENV = "${env.GIT_BRANCH == 'main' ? 'prod' : 'dev'}"

        // Slack 알림 채널
        SLACK_CHANNEL = '#deployments'
    }

    // ============================================
    // Pipeline 옵션
    // ============================================
    options {
        // 빌드 히스토리 관리: 최근 10개만 보관
        buildDiscarder(logRotator(numToKeepStr: '10'))

        // 로그에 타임스탬프 추가
        timestamps()

        // 타임아웃 설정: 30분 초과 시 빌드 중단
        timeout(time: 30, unit: 'MINUTES')
    }

    // ============================================
    // Pipeline Stages
    // ============================================
    stages {
        // ========================================
        // Stage 1: Checkout
        // 소스 코드 체크아웃
        // ========================================
        stage('Checkout') {
            steps {
                script {
                    echo "Checking out branch: ${env.GIT_BRANCH}"
                    // SCM(Source Code Management)에서 코드 가져오기
                    checkout scm
                }
            }
        }

        // ========================================
        // Stage 2: Environment Setup
        // 환경별 설정 파일 로드
        // ========================================
        stage('Environment Setup') {
            steps {
                script {
                    echo "Setting up environment for: ${DEPLOY_ENV}"

                    // 환경별 .env 파일 로드
                    if (DEPLOY_ENV == 'prod') {
                        // Jenkins Credentials에서 운영 환경 파일 가져오기
                        withCredentials([file(credentialsId: 'prod-env-file', variable: 'ENV_FILE')]) {
                            sh 'cp $ENV_FILE .env.prod'
                        }
                    } else {
                        withCredentials([file(credentialsId: 'dev-env-file', variable: 'ENV_FILE')]) {
                            sh 'cp $ENV_FILE .env.dev'
                        }
                    }
                }
            }
        }

        // ========================================
        // Stage 3: Build
        // Gradle로 애플리케이션 빌드
        // ========================================
        stage('Build') {
            steps {
                script {
                    echo "Building backend application..."
                    dir('backend') {
                        sh '''
                            chmod +x gradlew
                            ./gradlew clean build -x test --no-daemon
                        '''
                    }
                }
            }
        }

        // ========================================
        // Stage 4: Test (병렬 실행)
        // 여러 테스트를 동시에 실행하여 시간 단축
        // ========================================
        stage('Test') {
            // parallel: 여러 stage를 동시에 실행
            parallel {
                // 단위 테스트
                stage('Unit Tests') {
                    steps {
                        script {
                            dir('backend') {
                                sh './gradlew test --no-daemon'
                            }
                        }
                    }
                }

                // 통합 테스트
                stage('Integration Tests') {
                    steps {
                        script {
                            dir('backend') {
                                // || true: 실패해도 계속 진행 (선택사항)
                                sh './gradlew integrationTest --no-daemon || true'
                            }
                        }
                    }
                }

                // 코드 품질 분석 (SonarQube)
                stage('Code Quality') {
                    steps {
                        script {
                            echo "Running SonarQube analysis..."
                            dir('backend') {
                                sh './gradlew sonarqube --no-daemon || true'
                            }
                        }
                    }
                }
            }
        }

        // ========================================
        // Stage 5: Security Scan
        // 의존성 취약점 스캔
        // ========================================
        stage('Security Scan') {
            steps {
                script {
                    echo "Running security vulnerability scan..."
                    sh '''
                        # OWASP Dependency Check
                        ./gradlew dependencyCheckAnalyze || true

                        echo "Checking for known vulnerabilities..."
                    '''
                }
            }
        }

        // ========================================
        // Stage 6: Build Docker Image
        // 환경별 Docker 이미지 빌드
        // ========================================
        stage('Build Docker Image') {
            steps {
                script {
                    echo "Building Docker image: ${FULL_IMAGE_NAME}"

                    if (DEPLOY_ENV == 'prod') {
                        // 운영 환경: Dockerfile.prod 사용
                        sh """
                            docker build -f docker/backend/Dockerfile.prod \
                                -t ${FULL_IMAGE_NAME} \
                                -t ${DOCKER_REGISTRY}/${IMAGE_NAME}:latest \
                                .
                        """
                    } else {
                        // 개발 환경: Dockerfile.dev 사용
                        sh """
                            docker build -f docker/backend/Dockerfile.dev \
                                -t ${FULL_IMAGE_NAME} \
                                .
                        """
                    }
                }
            }
        }

        // ========================================
        // Stage 7: Push Image
        // Docker Registry에 이미지 푸시
        // ========================================
        stage('Push Image') {
            steps {
                script {
                    echo "Pushing image to registry..."

                    // Docker Registry 로그인 및 푸시
                    docker.withRegistry("https://${DOCKER_REGISTRY}", 'docker-hub-credentials') {
                        sh "docker push ${FULL_IMAGE_NAME}"

                        // 운영 환경: latest 태그도 함께 푸시
                        if (DEPLOY_ENV == 'prod') {
                            sh "docker push ${DOCKER_REGISTRY}/${IMAGE_NAME}:latest"
                        }
                    }
                }
            }
        }

        // ========================================
        // Stage 8: Deploy to Development
        // 개발 서버에 자동 배포
        // when: develop 브랜치일 때만 실행
        // ========================================
        stage('Deploy to Development') {
            when {
                branch 'develop'
            }
            steps {
                script {
                    echo "Deploying to DEV environment..."

                    // SSH Agent로 개발 서버 접속
                    sshagent(['dev-server-ssh-key']) {
                        sh '''
                            ssh -o StrictHostKeyChecking=no ubuntu@dev-server << EOF
                                cd /opt/app
                                export IMAGE_TAG=${IMAGE_TAG}

                                # 최신 이미지 가져오기
                                docker-compose -f docker-compose.dev.yml pull backend

                                # 백엔드 재시작
                                docker-compose -f docker-compose.dev.yml up -d backend

                                # 로그 확인 (백그라운드)
                                docker-compose -f docker-compose.dev.yml logs -f --tail=100 backend &

                                # Health Check (30초 대기)
                                sleep 30
                                curl -f http://localhost:8080/actuator/health || exit 1
                            EOF
                        '''
                    }
                }
            }
        }

        // ========================================
        // Stage 9: Deploy to Production
        // 운영 서버에 Blue-Green 배포
        // when: main 브랜치일 때만 실행
        // ========================================
        stage('Deploy to Production') {
            when {
                branch 'main'
            }
            steps {
                script {
                    // !! 중요: 수동 승인 필수 !!
                    // 담당자가 확인 후 배포 버튼 클릭
                    input message: 'Deploy to Production?', ok: 'Deploy'

                    echo "Deploying to PROD environment (Blue-Green)..."

                    sshagent(['prod-server-ssh-key']) {
                        sh '''
                            ssh -o StrictHostKeyChecking=no ubuntu@prod-server << 'ENDSSH'
                                cd /opt/app
                                export IMAGE_TAG=${IMAGE_TAG}

                                # Blue-Green 배포 스크립트 실행
                                bash scripts/deploy/blue-green-deploy.sh backend
                            ENDSSH
                        '''
                    }
                }
            }
        }

        // ========================================
        // Stage 10: Smoke Tests
        // 운영 환경 검증 테스트
        // ========================================
        stage('Smoke Tests') {
            when {
                branch 'main'
            }
            steps {
                script {
                    echo "Running smoke tests on production..."

                    sh '''
                        # Health check
                        curl -f https://api.yourdomain.com/actuator/health

                        # 기본 API 테스트
                        curl -f https://api.yourdomain.com/api/v1/status
                    '''
                }
            }
        }
    }

    // ============================================
    // Post Actions (빌드 후 처리)
    // ============================================
    post {
        // 성공 시
        success {
            script {
                echo "Build and deployment successful!"

                // Slack 알림 (성공)
                slackSend(
                    channel: SLACK_CHANNEL,
                    color: 'good',  // 녹색
                    message: "✅ Backend deployment successful\nBranch: ${env.GIT_BRANCH}\nCommit: ${env.GIT_COMMIT.take(7)}\nEnvironment: ${DEPLOY_ENV}"
                )
            }
        }

        // 실패 시
        failure {
            script {
                echo "Build or deployment failed!"

                // Slack 알림 (실패)
                slackSend(
                    channel: SLACK_CHANNEL,
                    color: 'danger',  // 빨간색
                    message: "❌ Backend deployment failed\nBranch: ${env.GIT_BRANCH}\nCommit: ${env.GIT_COMMIT.take(7)}\nEnvironment: ${DEPLOY_ENV}\nBuild URL: ${env.BUILD_URL}"
                )
            }
        }

        // 항상 실행
        always {
            script {
                // Docker 정리 (디스크 공간 확보)
                sh 'docker system prune -f'

                // 테스트 결과 아카이빙
                junit '**/build/test-results/**/*.xml' allowEmptyResults: true

                // 테스트 리포트 발행
                publishHTML([
                    reportDir: 'backend/build/reports/tests/test',
                    reportFiles: 'index.html',
                    reportName: 'Test Report'
                ])
            }
        }
    }
}
```

---

계속해서 나머지 파일들의 주석을 작성하겠습니다. 다음 섹션을 이어서 작성하겠습니다.

