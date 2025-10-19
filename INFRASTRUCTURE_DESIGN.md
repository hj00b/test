# 서버 인프라 및 CI/CD 설계 문서

## 1. 브랜치 전략 (Git Flow 기반)

```
main (production)
  └── production 배포용 브랜치
  └── 태그로 버전 관리 (v1.0.0, v1.1.0 등)

develop
  └── 개발 통합 브랜치
  ├── develop/be (백엔드 개발)
  └── develop/fe (프론트엔드 개발)

feature/*
  └── 기능 개발 브랜치 (develop/be 또는 develop/fe에서 분기)

hotfix/*
  └── 긴급 수정 브랜치 (main에서 분기)

release/*
  └── 배포 준비 브랜치 (develop에서 분기 → main 병합)
```

### 브랜치 워크플로우
```
1. 개발: feature/* → develop/be 또는 develop/fe → develop
2. 테스트: develop → release/* (QA 진행)
3. 배포: release/* → main (production 배포)
4. 긴급수정: hotfix/* → main & develop
```

---

## 2. 서버 환경 분리 전략

### **권장 구조: BE/FE 독립 서버 구성**

**이유:**
1. **독립적인 배포 주기**: BE/FE 각각 독립적으로 배포 가능
2. **확장성**: 트래픽에 따라 BE/FE 개별 스케일링 가능
3. **보안**: FE는 Public Subnet, BE는 Private Subnet 배치 가능
4. **CI/CD 효율성**: 변경사항이 없는 쪽은 배포 생략 가능

### 서버 구성

#### 개발 환경 (DEV)
```
┌─────────────────────────────────────┐
│   DEV Server (EC2 - t3.medium)     │
├─────────────────────────────────────┤
│  Nginx (Reverse Proxy)             │
│    ├── dev-api.domain.com → BE     │
│    └── dev.domain.com → FE         │
├─────────────────────────────────────┤
│  Docker Containers                  │
│    ├── backend-dev (Spring Boot)   │
│    ├── frontend-dev (React)        │
│    └── postgresql-dev              │
└─────────────────────────────────────┘
```

#### 운영 환경 (PROD) - Blue/Green 무중단 배포
```
┌──────────────────────────────────────────┐
│        AWS Application Load Balancer     │
│     (prod-api.domain.com, prod.domain.com)│
└────────────────┬─────────────────────────┘
                 │
        ┌────────┴────────┐
        │                 │
┌───────▼──────┐  ┌──────▼───────┐
│  BLUE Server │  │ GREEN Server │
│  (EC2)       │  │  (EC2)       │
├──────────────┤  ├──────────────┤
│ BE (Blue)    │  │ BE (Green)   │
│ FE (Blue)    │  │ FE (Green)   │
│ PostgreSQL   │  │ PostgreSQL   │
└──────────────┘  └──────────────┘
```

---

## 3. 인프라 아키텍처

### 3.1 네트워크 구조 (AWS)

```
VPC (10.0.0.0/16)
├── Public Subnet (10.0.1.0/24)
│   ├── Bastion Host
│   ├── Jenkins Server
│   └── Application Load Balancer
│
├── Private Subnet (10.0.10.0/24)
│   ├── Backend Servers (Blue/Green)
│   └── Frontend Servers (Blue/Green)
│
└── Database Subnet (10.0.20.0/24)
    └── RDS PostgreSQL (Multi-AZ)
```

### 3.2 보안 그룹 설정

**ALB Security Group:**
- Inbound: 80 (HTTP), 443 (HTTPS) from 0.0.0.0/0
- Outbound: All traffic to VPC

**Backend Security Group:**
- Inbound: 8080 from ALB SG
- Outbound: 5432 to RDS SG

**Frontend Security Group:**
- Inbound: 80, 3000 from ALB SG
- Outbound: All traffic

**RDS Security Group:**
- Inbound: 5432 from Backend SG
- Outbound: None

---

## 4. CI/CD 파이프라인

### 4.1 배포 플로우

```
┌──────────────┐
│  Git Push    │
│  (develop/be)│
└──────┬───────┘
       │
       ▼
┌──────────────────────────────────────┐
│  Jenkins Pipeline Trigger            │
│  (Webhook 또는 Polling)              │
└──────┬───────────────────────────────┘
       │
       ▼
┌──────────────────────────────────────┐
│  1. Build Stage                      │
│     - Maven/Gradle Build (BE)        │
│     - npm build (FE)                 │
│     - Docker Image Build             │
└──────┬───────────────────────────────┘
       │
       ▼
┌──────────────────────────────────────┐
│  2. Test Stage                       │
│     - Unit Tests                     │
│     - Integration Tests              │
│     - Code Quality (SonarQube)       │
└──────┬───────────────────────────────┘
       │
       ▼
┌──────────────────────────────────────┐
│  3. Push Image Stage                 │
│     - Docker Hub / ECR Push          │
│     - Tag with Git Commit SHA        │
└──────┬───────────────────────────────┘
       │
       ▼
┌──────────────────────────────────────┐
│  4. Deploy Stage (Blue-Green)        │
│     - Deploy to Green Server         │
│     - Health Check                   │
│     - Switch ALB Target              │
│     - Keep Blue as Standby           │
└──────────────────────────────────────┘
```

### 4.2 환경별 배포 전략

**개발 환경 (develop):**
- 자동 배포 (Auto Deploy)
- develop 브랜치 푸시 시 즉시 배포
- 롤링 배포 (다운타임 허용)

**운영 환경 (main):**
- 수동 승인 후 배포 (Manual Approval)
- Blue-Green 무중단 배포
- 배포 후 5분간 Blue 유지 (롤백 대비)

---

## 5. 무중단 배포 전략: Blue-Green

### 장점
- 완전한 무중단 배포
- 즉시 롤백 가능 (ALB Target Group 스위치)
- 배포 전 충분한 테스트 가능

### 배포 프로세스

```bash
# 1. Green 서버에 새 버전 배포
docker-compose -f docker-compose.prod.yml up -d

# 2. Health Check (30초 대기)
for i in {1..30}; do
  curl -f http://green-server:8080/actuator/health && break
  sleep 1
done

# 3. ALB Target Group 스위치
aws elbv2 modify-listener \
  --listener-arn $LISTENER_ARN \
  --default-actions TargetGroupArn=$GREEN_TARGET_GROUP

# 4. Blue 서버 모니터링 후 종료 (5분 대기)
sleep 300
docker-compose -f docker-compose.prod.blue.yml down
```

---

## 6. 환경 변수 관리

### 우선순위
1. **개발 로컬**: `.env.local` (Git 미포함)
2. **개발 서버**: Jenkins Credentials + `.env.dev`
3. **운영 서버**: AWS Parameter Store / Secrets Manager

### 보안 레벨
- **Low**: 포트, 호스트명 → `.env` 파일
- **Medium**: API Keys → Jenkins Credentials
- **High**: DB 비밀번호, AWS Keys → AWS Secrets Manager

---

## 7. 모니터링 및 로깅

```
Application Logs → CloudWatch Logs
Performance → CloudWatch Metrics
Alerts → CloudWatch Alarms → SNS → Email/Slack
APM → Prometheus + Grafana
```

### 주요 메트릭
- CPU/Memory 사용률
- 응답 시간 (P95, P99)
- 에러율 (4xx, 5xx)
- DB Connection Pool

---

## 8. 예상 비용 (AWS)

**개발 환경:**
- EC2 t3.medium (1대): $30/월
- RDS db.t3.micro: $15/월
- **총 약 $50/월**

**운영 환경:**
- EC2 t3.large (2대): $120/월
- ALB: $20/월
- RDS db.t3.small (Multi-AZ): $50/월
- **총 약 $190/월**

---

## 9. 마이그레이션 로드맵

### Phase 1: 로컬 개발 (현재 - Windows)
- Docker Desktop 설치
- docker-compose로 로컬 환경 구축

### Phase 2: Jenkins 구축
- Jenkins 서버 구축 (EC2 or Docker)
- Pipeline 작성 및 테스트

### Phase 3: DEV 서버 배포
- EC2 인스턴스 생성
- Docker 환경 구축
- CI/CD 자동화 완료

### Phase 4: PROD 서버 배포
- Blue-Green 환경 구축
- ALB 설정
- 무중단 배포 테스트

---

## 10. 체크리스트

### 보안
- [ ] SSH Key 기반 인증 (비밀번호 비활성화)
- [ ] Security Group 최소 권한 원칙
- [ ] 환경 변수 암호화 (AWS Secrets Manager)
- [ ] SSL/TLS 인증서 적용 (Let's Encrypt or ACM)
- [ ] Docker Image 취약점 스캔 (Trivy)

### 백업
- [ ] RDS 자동 백업 (7일 보관)
- [ ] 애플리케이션 로그 보관 (S3 + Glacier)
- [ ] Docker Volume 백업

### 성능
- [ ] CDN 적용 (CloudFront)
- [ ] DB 인덱스 최적화
- [ ] 캐싱 전략 (Redis)

---

## 참고 문서
- [Spring Boot Docker Best Practices](https://spring.io/guides/topicals/spring-boot-docker/)
- [AWS Blue-Green Deployment](https://docs.aws.amazon.com/whitepapers/latest/blue-green-deployments/welcome.html)
- [Jenkins Pipeline Syntax](https://www.jenkins.io/doc/book/pipeline/syntax/)
