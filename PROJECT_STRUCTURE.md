# 프로젝트 디렉토리 구조

```
startpjt/
├── backend/                          # Spring Boot 백엔드
│   ├── src/
│   │   ├── main/
│   │   │   ├── java/
│   │   │   └── resources/
│   │   │       ├── application.yml
│   │   │       ├── application-dev.yml
│   │   │       └── application-prod.yml
│   │   └── test/
│   ├── build.gradle (또는 pom.xml)
│   ├── Dockerfile.dev
│   └── Dockerfile.prod
│
├── frontend/                         # React 프론트엔드
│   ├── public/
│   ├── src/
│   │   ├── components/
│   │   ├── pages/
│   │   ├── services/
│   │   └── App.js
│   ├── package.json
│   ├── .env.development
│   ├── .env.production
│   ├── Dockerfile.dev
│   └── Dockerfile.prod
│
├── docker/                           # Docker 설정 파일들
│   ├── backend/
│   │   ├── Dockerfile.dev
│   │   └── Dockerfile.prod
│   ├── frontend/
│   │   ├── Dockerfile.dev
│   │   ├── Dockerfile.prod
│   │   └── nginx.conf
│   ├── nginx/
│   │   ├── nginx.conf
│   │   ├── nginx.dev.conf
│   │   └── nginx.prod.conf
│   └── postgresql/
│       └── init.sql
│
├── nginx/                            # Nginx 설정
│   ├── conf.d/
│   │   ├── backend.conf
│   │   └── frontend.conf
│   └── ssl/                          # SSL 인증서 (production)
│
├── jenkins/                          # Jenkins 설정
│   ├── Jenkinsfile.backend
│   ├── Jenkinsfile.frontend
│   └── Jenkinsfile.deploy
│
├── scripts/                          # 배포 및 운영 스크립트
│   ├── deploy/
│   │   ├── blue-green-deploy.sh
│   │   ├── rolling-deploy.sh
│   │   └── rollback.sh
│   ├── health-check/
│   │   ├── backend-health.sh
│   │   └── frontend-health.sh
│   └── backup/
│       ├── db-backup.sh
│       └── volume-backup.sh
│
├── .github/                          # GitHub Actions (옵션)
│   └── workflows/
│       ├── backend-ci.yml
│       └── frontend-ci.yml
│
├── docker-compose.dev.yml            # 개발 환경용
├── docker-compose.prod.yml           # 운영 환경용 (Blue)
├── docker-compose.prod.green.yml    # 운영 환경용 (Green)
│
├── .env.dev.example                  # 개발 환경 변수 예시
├── .env.prod.example                 # 운영 환경 변수 예시
│
├── .gitignore
├── README.md
├── INFRASTRUCTURE_DESIGN.md          # 인프라 설계 문서
└── DEPLOYMENT_GUIDE.md               # 배포 가이드
```

## 주요 디렉토리 설명

### `/backend`
Spring Boot 애플리케이션 소스 코드
- `application-{env}.yml`: 환경별 설정 파일
- `Dockerfile.dev/prod`: 환경별 Docker 이미지 빌드 파일

### `/frontend`
React 애플리케이션 소스 코드
- `.env.development/production`: 환경별 환경 변수
- `Dockerfile.dev/prod`: 환경별 Docker 이미지 빌드 파일

### `/docker`
모든 Docker 관련 설정 파일 중앙 관리
- 각 서비스별 Dockerfile 및 설정 파일

### `/jenkins`
Jenkins Pipeline 파일
- `Jenkinsfile.backend`: 백엔드 CI/CD
- `Jenkinsfile.frontend`: 프론트엔드 CI/CD
- `Jenkinsfile.deploy`: 통합 배포

### `/scripts`
운영 자동화 스크립트
- `deploy/`: 배포 관련 스크립트
- `health-check/`: 헬스 체크 스크립트
- `backup/`: 백업 스크립트

### `/nginx`
Nginx 리버스 프록시 설정
- 백엔드/프론트엔드 라우팅
- SSL 설정
- 로드 밸런싱

## 환경별 파일 구분

| 파일 | 개발(DEV) | 운영(PROD) |
|------|----------|-----------|
| Dockerfile | `Dockerfile.dev` | `Dockerfile.prod` |
| docker-compose | `docker-compose.dev.yml` | `docker-compose.prod.yml` |
| 환경변수 | `.env.dev` | `.env.prod` |
| Nginx | `nginx.dev.conf` | `nginx.prod.conf` |
| Spring Profile | `application-dev.yml` | `application-prod.yml` |

## Git 관리 전략

### Git에 포함
- 소스 코드
- Dockerfile
- docker-compose 템플릿
- Jenkins Pipeline
- `.env.example` 파일

### Git에서 제외 (.gitignore)
- `.env` (실제 환경 변수)
- `node_modules/`
- `build/`, `dist/`
- 로그 파일
- SSL 인증서
- AWS 키
