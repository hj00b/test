# 프로젝트 요약 - Full Stack Infrastructure

## 개요

이 프로젝트는 **운영 환경과 개발 환경이 완전히 분리**된 Full Stack 애플리케이션 인프라입니다.
**Docker + Jenkins를 활용한 CI/CD 파이프라인**과 **Blue-Green 무중단 배포**를 지원합니다.

---

## 핵심 특징

### ✅ 완전히 분리된 환경
- **개발 환경 (DEV)**: 자동 배포, 빠른 피드백
- **운영 환경 (PROD)**: 수동 승인, Blue-Green 무중단 배포

### ✅ 브랜치 전략 (Git Flow)
```
main (production) ← release/* ← develop ← feature/*
                  ← hotfix/*
```

### ✅ BE/FE 독립 서버 구성
- 백엔드와 프론트엔드 각각 독립적으로 배포 가능
- 변경사항이 없는 쪽은 배포 생략
- 트래픽에 따라 개별 스케일링 가능

### ✅ 무중단 배포 (Blue-Green)
- 완전한 무중단 배포
- 즉시 롤백 가능
- 배포 중 충분한 테스트 시간 확보

### ✅ 보안 중심 설계
- 환경 변수 암호화 (AWS Secrets Manager)
- Docker 이미지 취약점 스캔 (Trivy)
- SSL/TLS 인증서 적용
- 최소 권한 원칙 적용

---

## 기술 스택

| 영역 | 기술 |
|------|------|
| **Backend** | Java 17, Spring Boot 3.x |
| **Frontend** | React 18, Node.js 18 |
| **Database** | PostgreSQL 15, Redis 7 |
| **Containerization** | Docker, Docker Compose |
| **CI/CD** | Jenkins Pipeline |
| **Reverse Proxy** | Nginx |
| **Cloud** | AWS (EC2, RDS, ALB, S3) |
| **Monitoring** | CloudWatch, Prometheus, Grafana |

---

## 디렉토리 구조

```
startpjt/
├── backend/                      # Spring Boot 애플리케이션
├── frontend/                     # React 애플리케이션
├── docker/                       # Docker 설정 파일
│   ├── backend/                  # Backend Dockerfile
│   ├── frontend/                 # Frontend Dockerfile
│   ├── nginx/                    # Nginx 설정
│   └── postgresql/               # DB 초기화 스크립트
├── jenkins/                      # Jenkins Pipeline 파일
│   ├── Jenkinsfile.backend
│   └── Jenkinsfile.frontend
├── nginx/                        # Nginx 리버스 프록시 설정
├── scripts/                      # 배포 및 운영 스크립트
│   ├── deploy/                   # 배포 스크립트
│   │   ├── blue-green-deploy.sh
│   │   └── rollback.sh
│   ├── health-check/             # 헬스 체크 스크립트
│   └── backup/                   # 백업 스크립트
├── docker-compose.dev.yml        # 개발 환경
├── docker-compose.prod.yml       # 운영 환경 (Blue)
├── docker-compose.prod.green.yml # 운영 환경 (Green)
├── .env.dev.example              # 개발 환경 변수 예시
├── .env.prod.example             # 운영 환경 변수 예시
└── Makefile                      # 자동화 명령어
```

---

## CI/CD 파이프라인

### 개발 환경 (develop 브랜치)

```
Git Push (develop) → Jenkins Webhook
  → Build & Test
  → Docker Image Build
  → Push to Registry
  → Auto Deploy to DEV Server
  → Health Check
  → Slack Notification
```

**특징:**
- 자동 배포 (Auto Deploy)
- 롤링 업데이트
- 빠른 피드백 (5-10분)

### 운영 환경 (main 브랜치)

```
Git Push (main) → Jenkins Webhook
  → Build & Test
  → Security Scan
  → Docker Image Build
  → Push to Registry
  → Manual Approval ⚠️
  → Blue-Green Deploy
  → Smoke Test
  → Traffic Switch
  → Keep Blue for 5min (Rollback Ready)
  → Cleanup Old Version
  → Slack Notification
```

**특징:**
- 수동 승인 필수
- Blue-Green 무중단 배포
- 즉시 롤백 가능
- 배포 시간: 10-15분

---

## Blue-Green 배포 프로세스

### 1단계: Green 환경 준비
```bash
# Green 서버에 새 버전 배포
docker-compose -f docker-compose.prod.green.yml up -d

# Health Check (30초 대기)
./scripts/health-check/backend-health.sh green-server 8081
```

### 2단계: 트래픽 전환
```bash
# Nginx 또는 ALB를 Green으로 전환
aws elbv2 modify-listener \
  --listener-arn $LISTENER_ARN \
  --default-actions TargetGroupArn=$GREEN_TARGET_GROUP
```

### 3단계: Blue 환경 정리
```bash
# 5분 대기 (롤백 대비)
sleep 300

# Blue 서버 종료
docker-compose -f docker-compose.prod.yml down
```

### 롤백 (필요 시)
```bash
# ALB를 Blue로 다시 전환 (즉시 롤백)
./scripts/deploy/rollback.sh all
```

---

## 환경별 서버 구성

### 개발 환경
```
┌─────────────────────────────┐
│  DEV Server (EC2 t3.medium) │
├─────────────────────────────┤
│  Nginx Reverse Proxy        │
│    ├── /api → Backend:8080  │
│    └── / → Frontend:3000    │
├─────────────────────────────┤
│  Docker Containers          │
│    ├── backend-dev          │
│    ├── frontend-dev         │
│    ├── postgres-dev         │
│    └── redis-dev            │
└─────────────────────────────┘
```

### 운영 환경 (Blue-Green)
```
┌────────────────────────────┐
│  Application Load Balancer │
└───────────┬────────────────┘
            │
    ┌───────┴────────┐
    │                │
┌───▼─────┐    ┌────▼────┐
│  Blue   │    │  Green  │
│ Server  │    │ Server  │
│(Active) │    │(Standby)│
└─────────┘    └─────────┘
    │                │
    └────────┬───────┘
         ┌───▼────┐
         │  RDS   │
         │(Multi-AZ)│
         └────────┘
```

---

## 주요 명령어

### 로컬 개발 (Windows)

```bash
# 개발 환경 시작
make dev-up
# 또는
docker-compose -f docker-compose.dev.yml up -d

# 로그 확인
make dev-logs

# 헬스 체크
make health-all

# 종료
make dev-down
```

### 배포

```bash
# 개발 서버 배포 (자동)
git push origin develop

# 운영 서버 배포 (수동 승인 필요)
git push origin main
# Jenkins에서 수동 승인 후 진행

# 긴급 롤백
ssh ubuntu@prod-server
./scripts/deploy/rollback.sh all
```

### 모니터링

```bash
# 헬스 체크
curl http://localhost:8080/actuator/health
curl http://localhost:3000/health

# 컨테이너 상태
docker ps

# 리소스 사용량
docker stats

# 로그 확인
docker-compose logs -f [service-name]
```

---

## 보안 체크리스트

### 인프라 보안
- ✅ SSH Key 기반 인증
- ✅ Security Group 최소 권한
- ✅ SSL/TLS 인증서 적용
- ✅ 환경 변수 암호화

### 애플리케이션 보안
- ✅ Docker 이미지 스캔 (Trivy)
- ✅ 의존성 취약점 체크
- ✅ CORS 정책 적용
- ✅ Rate Limiting

### 데이터 보안
- ✅ RDS 자동 백업 (7일)
- ✅ 데이터 암호화 (at rest, in transit)
- ✅ 정기 백업 스크립트

---

## 예상 비용 (AWS 기준)

| 환경 | 구성 | 월 예상 비용 |
|------|------|-------------|
| **개발** | EC2 t3.medium (1대)<br>RDS db.t3.micro | $50 |
| **운영** | EC2 t3.large (2대)<br>ALB<br>RDS db.t3.small (Multi-AZ) | $190 |
| **총합** | | **$240/월** |

### 비용 절감 팁
- Savings Plans 사용 (최대 72% 절감)
- Reserved Instances (1년 약정)
- 개발 서버 야간/주말 자동 중지

---

## 마이그레이션 로드맵

### Phase 1: 로컬 개발 (완료 ✅)
- ✅ Docker Compose로 로컬 환경 구축
- ✅ 백엔드/프론트엔드 개발

### Phase 2: Jenkins CI/CD (2-3일)
- Jenkins 서버 구축
- Pipeline 작성 및 테스트
- Webhook 연동

### Phase 3: 개발 서버 배포 (1-2일)
- EC2 인스턴스 생성 및 설정
- Docker 환경 구축
- CI/CD 자동화 완료

### Phase 4: 운영 서버 배포 (3-5일)
- Blue-Green 환경 구축
- ALB 설정
- 무중단 배포 테스트
- 모니터링 및 알림 설정

### Phase 5: 최적화 (지속)
- 성능 튜닝
- 비용 최적화
- 보안 강화

---

## 문서

| 문서 | 설명 |
|------|------|
| [README.md](README.md) | 프로젝트 개요 및 시작 가이드 |
| [QUICK_START.md](QUICK_START.md) | 5분 안에 시작하기 |
| [INFRASTRUCTURE_DESIGN.md](INFRASTRUCTURE_DESIGN.md) | 인프라 설계 상세 문서 |
| [PROJECT_STRUCTURE.md](PROJECT_STRUCTURE.md) | 디렉토리 구조 설명 |
| [DEPLOYMENT_GUIDE.md](DEPLOYMENT_GUIDE.md) | 배포 가이드 (상세) |

---

## 다음 단계

### 즉시 시작하려면
→ [QUICK_START.md](QUICK_START.md) 참고

### 인프라 이해하려면
→ [INFRASTRUCTURE_DESIGN.md](INFRASTRUCTURE_DESIGN.md) 참고

### 배포 방법 이해하려면
→ [DEPLOYMENT_GUIDE.md](DEPLOYMENT_GUIDE.md) 참고

---

## 지원 및 문의

- **이슈 제기**: GitHub Issues
- **개발 질문**: Slack #dev-support
- **긴급 문제**: oncall@example.com

---

## 라이센스

MIT License
