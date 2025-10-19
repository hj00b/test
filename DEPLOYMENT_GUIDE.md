# 배포 가이드

이 문서는 개발 환경부터 운영 환경까지의 전체 배포 프로세스를 단계별로 설명합니다.

## 목차

1. [로컬 개발 환경 (Windows)](#1-로컬-개발-환경-windows)
2. [개발 서버 구축 (EC2)](#2-개발-서버-구축-ec2)
3. [Jenkins 구축](#3-jenkins-구축)
4. [운영 서버 구축 (Blue-Green)](#4-운영-서버-구축-blue-green)
5. [CI/CD 파이프라인 설정](#5-cicd-파이프라인-설정)
6. [모니터링 및 알림](#6-모니터링-및-알림)

---

## 1. 로컬 개발 환경 (Windows)

### 1.1 사전 요구사항 설치

```powershell
# Docker Desktop 설치
# https://www.docker.com/products/docker-desktop 에서 다운로드

# Git 설치
winget install Git.Git

# Node.js 설치
winget install OpenJS.NodeJS.LTS

# Java JDK 설치
winget install EclipseAdoptium.Temurin.17.JDK
```

### 1.2 프로젝트 설정

```bash
# 저장소 클론
git clone <repository-url>
cd startpjt

# 환경 변수 파일 생성
cp .env.dev.example .env.dev

# .env.dev 파일 수정 (필요한 값 설정)
notepad .env.dev
```

### 1.3 로컬 실행

```bash
# Docker Compose로 전체 서비스 실행
docker-compose -f docker-compose.dev.yml up -d

# 로그 확인
docker-compose -f docker-compose.dev.yml logs -f

# 특정 서비스만 재시작
docker-compose -f docker-compose.dev.yml restart backend

# 중지
docker-compose -f docker-compose.dev.yml down
```

### 1.4 개별 서비스 개발

**Backend 개발 (IntelliJ/Eclipse):**

```bash
cd backend
./gradlew bootRun --args='--spring.profiles.active=dev'
```

**Frontend 개발 (VS Code):**

```bash
cd frontend
npm install
npm start
```

---

## 2. 개발 서버 구축 (EC2)

### 2.1 EC2 인스턴스 생성

```bash
# AWS Console에서 EC2 인스턴스 생성
# - AMI: Ubuntu Server 22.04 LTS
# - Instance Type: t3.medium
# - Storage: 30GB gp3
# - Security Group: 22, 80, 443, 8080, 3000 포트 오픈
```

### 2.2 서버 초기 설정

```bash
# SSH 접속
ssh -i your-key.pem ubuntu@<ec2-public-ip>

# 시스템 업데이트
sudo apt update && sudo apt upgrade -y

# Docker 설치
curl -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh
sudo usermod -aG docker ubuntu

# Docker Compose 설치
sudo curl -L "https://github.com/docker/compose/releases/download/v2.20.0/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
sudo chmod +x /usr/local/bin/docker-compose

# 재로그인 (docker 그룹 적용)
exit
ssh -i your-key.pem ubuntu@<ec2-public-ip>
```

### 2.3 애플리케이션 배포

```bash
# 애플리케이션 디렉토리 생성
sudo mkdir -p /opt/app
sudo chown ubuntu:ubuntu /opt/app
cd /opt/app

# Git 저장소 클론
git clone <repository-url> .

# 환경 변수 설정
cp .env.dev.example .env.dev
nano .env.dev  # 실제 값 입력

# Docker Compose로 실행
docker-compose -f docker-compose.dev.yml up -d

# 로그 확인
docker-compose -f docker-compose.dev.yml logs -f
```

### 2.4 도메인 및 SSL 설정

```bash
# Let's Encrypt SSL 인증서 발급
sudo apt install certbot python3-certbot-nginx -y

# 인증서 발급
sudo certbot --nginx -d dev.yourdomain.com

# 자동 갱신 설정
sudo certbot renew --dry-run
```

---

## 3. Jenkins 구축

### 3.1 Jenkins 서버 설정

```bash
# Jenkins용 EC2 인스턴스 생성 (t3.small 이상)
# Docker로 Jenkins 실행
docker run -d \
  --name jenkins \
  -p 8080:8080 -p 50000:50000 \
  -v jenkins_home:/var/jenkins_home \
  -v /var/run/docker.sock:/var/run/docker.sock \
  jenkins/jenkins:lts

# 초기 비밀번호 확인
docker exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword

# 브라우저에서 http://<jenkins-server>:8080 접속
```

### 3.2 Jenkins 플러그인 설치

필수 플러그인:
- Docker Pipeline
- Git
- Slack Notification
- Blue Ocean
- Credentials Binding
- SSH Agent

### 3.3 Jenkins Credentials 설정

**Manage Jenkins → Credentials → Global → Add Credentials**

1. **docker-hub-credentials** (Username with password)
   - Docker Hub 또는 ECR 인증 정보

2. **dev-server-ssh-key** (SSH Username with private key)
   - 개발 서버 SSH 키

3. **prod-server-ssh-key** (SSH Username with private key)
   - 운영 서버 SSH 키

4. **dev-env-file** (Secret file)
   - .env.dev 파일

5. **prod-env-file** (Secret file)
   - .env.prod 파일

### 3.4 Pipeline Job 생성

**Backend Pipeline:**

```groovy
// New Item → Pipeline → Pipeline script from SCM
// Repository: <your-git-repo>
// Script Path: jenkins/Jenkinsfile.backend
```

**Frontend Pipeline:**

```groovy
// New Item → Pipeline → Pipeline script from SCM
// Repository: <your-git-repo>
// Script Path: jenkins/Jenkinsfile.frontend
```

### 3.5 Webhook 설정

**GitHub Webhook:**

```
Payload URL: http://<jenkins-server>:8080/github-webhook/
Content type: application/json
Events: Push events, Pull requests
```

---

## 4. 운영 서버 구축 (Blue-Green)

### 4.1 운영 서버 인스턴스 생성

```bash
# Blue 서버 (EC2 인스턴스)
# - AMI: Ubuntu Server 22.04 LTS
# - Instance Type: t3.large
# - Storage: 50GB gp3

# Green 서버 (동일 스펙)
```

### 4.2 Application Load Balancer 설정

**AWS Console → EC2 → Load Balancers:**

1. **Create Load Balancer**
   - Type: Application Load Balancer
   - Scheme: Internet-facing
   - Listeners: HTTP (80), HTTPS (443)

2. **Target Groups 생성**
   - backend-blue-tg (Port 8080)
   - backend-green-tg (Port 8080)
   - frontend-blue-tg (Port 3000)
   - frontend-green-tg (Port 3000)

3. **Health Check 설정**
   - Backend: `/actuator/health`
   - Frontend: `/health`
   - Interval: 30s
   - Timeout: 5s
   - Healthy threshold: 2
   - Unhealthy threshold: 3

4. **SSL/TLS 인증서 연결**
   - AWS Certificate Manager에서 인증서 발급
   - HTTPS 리스너에 연결

### 4.3 RDS (PostgreSQL) 설정

```bash
# AWS Console → RDS → Create database
# - Engine: PostgreSQL 15
# - Template: Production
# - Instance class: db.t3.small
# - Multi-AZ: Yes
# - Storage: 100GB gp3
# - Automated backups: 7 days
```

### 4.4 서버 초기 설정

**Blue 서버:**

```bash
ssh -i your-key.pem ubuntu@<blue-server>

# Docker 설치 (개발 서버와 동일)
curl -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh

# 애플리케이션 설정
sudo mkdir -p /opt/app
sudo chown ubuntu:ubuntu /opt/app
cd /opt/app

git clone <repository-url> .

# 운영 환경 변수 설정
cp .env.prod.example .env.prod
nano .env.prod  # RDS 엔드포인트, 실제 비밀번호 등 입력

# 배포 스크립트 실행 권한
chmod +x scripts/deploy/*.sh

# Docker Compose로 Blue 환경 실행
docker-compose -f docker-compose.prod.yml up -d
```

**Green 서버:** (동일한 과정 반복)

### 4.5 Nginx 로드 밸런서 설정

```bash
# Nginx 서버 (별도 인스턴스 또는 ALB 사용)
sudo apt install nginx -y

# 설정 파일 복사
sudo cp docker/nginx/nginx.prod.conf /etc/nginx/nginx.conf

# 도메인 수정
sudo nano /etc/nginx/nginx.conf
# yourdomain.com을 실제 도메인으로 변경

# SSL 인증서 설정
sudo mkdir -p /etc/nginx/ssl
# 인증서 파일 업로드 또는 Let's Encrypt 사용

# Nginx 재시작
sudo nginx -t
sudo systemctl restart nginx
```

---

## 5. CI/CD 파이프라인 설정

### 5.1 배포 플로우

```
┌─────────────┐
│  Git Push   │
│  (develop)  │
└──────┬──────┘
       │
       ▼
┌─────────────────────┐
│  Jenkins Webhook    │
└──────┬──────────────┘
       │
       ▼
┌─────────────────────┐
│  Build & Test       │
│  - Gradle/npm build │
│  - Unit tests       │
│  - Integration tests│
└──────┬──────────────┘
       │
       ▼
┌─────────────────────┐
│  Docker Image Build │
│  - Multi-stage      │
│  - Push to Registry │
└──────┬──────────────┘
       │
       ▼
┌─────────────────────┐
│  Deploy to DEV      │
│  - Auto deployment  │
└─────────────────────┘

(main 브랜치는 수동 승인 후 Blue-Green 배포)
```

### 5.2 환경별 배포 전략

**개발 환경 (develop 브랜치):**
- 자동 배포
- 롤링 업데이트 (짧은 다운타임 허용)
- 빠른 피드백

**운영 환경 (main 브랜치):**
- 수동 승인 필수
- Blue-Green 무중단 배포
- Smoke Test 후 완료
- 5분간 Blue 유지 (롤백 대비)

### 5.3 배포 명령어

**개발 환경 배포:**

```bash
# Jenkins에서 자동 실행 또는 수동 실행
ssh ubuntu@dev-server << 'EOF'
  cd /opt/app
  git pull origin develop
  docker-compose -f docker-compose.dev.yml pull
  docker-compose -f docker-compose.dev.yml up -d
EOF
```

**운영 환경 배포 (Blue-Green):**

```bash
# Jenkins에서 실행 또는 수동 실행
ssh ubuntu@prod-server
cd /opt/app

# Blue-Green 배포 스크립트 실행
./scripts/deploy/blue-green-deploy.sh all

# 또는 개별 배포
./scripts/deploy/blue-green-deploy.sh backend
./scripts/deploy/blue-green-deploy.sh frontend
```

**롤백:**

```bash
ssh ubuntu@prod-server
cd /opt/app
./scripts/deploy/rollback.sh all
```

---

## 6. 모니터링 및 알림

### 6.1 CloudWatch 설정

**메트릭 설정:**

```bash
# CloudWatch Agent 설치 (EC2 인스턴스)
wget https://s3.amazonaws.com/amazoncloudwatch-agent/ubuntu/amd64/latest/amazon-cloudwatch-agent.deb
sudo dpkg -i amazon-cloudwatch-agent.deb

# 설정 파일 생성
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-config-wizard
```

**주요 메트릭:**
- CPU 사용률 > 80%
- Memory 사용률 > 80%
- Disk 사용률 > 85%
- 4xx/5xx 에러율 > 5%

### 6.2 Slack 알림 설정

**Slack Webhook 생성:**

```bash
# Slack Workspace → Apps → Incoming Webhooks
# Webhook URL 복사

# Jenkins에 Webhook URL 저장
# Manage Jenkins → Configure System → Slack
# Workspace: your-workspace
# Credential: Slack Webhook URL
```

**Jenkinsfile에서 사용:**

```groovy
post {
    success {
        slackSend(
            channel: '#deployments',
            color: 'good',
            message: "✅ Deployment successful"
        )
    }
}
```

### 6.3 로그 관리

**CloudWatch Logs:**

```bash
# Docker 로그를 CloudWatch로 전송
# docker-compose.yml에 추가:
logging:
  driver: awslogs
  options:
    awslogs-region: ap-northeast-2
    awslogs-group: /ecs/app
    awslogs-stream: backend
```

**로그 보관 정책:**
- 애플리케이션 로그: 30일
- 접근 로그 (Nginx): 90일
- 에러 로그: 180일

---

## 7. 체크리스트

### 배포 전 체크리스트

- [ ] 환경 변수 파일 확인 (.env.prod)
- [ ] Docker 이미지 빌드 성공 확인
- [ ] 모든 테스트 통과 확인
- [ ] 데이터베이스 마이그레이션 스크립트 준비
- [ ] 백업 완료 확인
- [ ] 롤백 계획 수립

### 배포 후 체크리스트

- [ ] Health Check 통과 확인
- [ ] Smoke Test 실행
- [ ] 로그 확인 (에러 없는지)
- [ ] 메트릭 모니터링 (CPU, Memory, Response Time)
- [ ] 알림 정상 작동 확인
- [ ] 구 버전 컨테이너 정리

---

## 8. 문제 해결

### 8.1 배포 실패 시

```bash
# 1. 로그 확인
docker-compose logs -f [service-name]

# 2. 컨테이너 상태 확인
docker ps -a

# 3. Health Check 실패 시
curl -v http://localhost:8080/actuator/health

# 4. 롤백 실행
./scripts/deploy/rollback.sh all
```

### 8.2 성능 이슈

```bash
# 컨테이너 리소스 사용량 확인
docker stats

# 데이터베이스 연결 풀 확인
docker exec -it backend bash
curl http://localhost:8080/actuator/metrics/hikaricp.connections
```

### 8.3 데이터베이스 마이그레이션 실패

```bash
# 마이그레이션 히스토리 확인
docker exec -it postgres psql -U appuser -d appdb
SELECT * FROM flyway_schema_history;

# 수동 롤백
-- SQL 스크립트 실행
```

---

## 9. 참고 자료

- [Docker 공식 문서](https://docs.docker.com/)
- [Jenkins Pipeline 문서](https://www.jenkins.io/doc/book/pipeline/)
- [AWS Best Practices](https://aws.amazon.com/architecture/well-architected/)
- [Spring Boot Actuator](https://docs.spring.io/spring-boot/docs/current/reference/html/actuator.html)
- [Nginx Load Balancing](https://docs.nginx.com/nginx/admin-guide/load-balancer/)

---

## 10. 긴급 연락처

- 개발팀 리더: dev-lead@example.com
- DevOps 엔지니어: devops@example.com
- 온콜 엔지니어: oncall@example.com
- Slack 채널: #prod-alerts
