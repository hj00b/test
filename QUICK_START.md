# Quick Start Guide

이 문서는 5분 안에 프로젝트를 시작하는 방법을 안내합니다.

## Windows 로컬 개발 환경 (5분 안에 시작)

### 1단계: 사전 요구사항 확인

```bash
# Docker Desktop이 설치되어 있고 실행 중인지 확인
docker --version
docker-compose --version
```

Docker Desktop이 없다면 https://www.docker.com/products/docker-desktop 에서 설치하세요.

### 2단계: 프로젝트 설정

```bash
# 저장소 클론
git clone <repository-url>
cd startpjt

# 환경 변수 파일 복사
copy .env.dev.example .env.dev

# (선택사항) 환경 변수 수정
notepad .env.dev
```

### 3단계: 애플리케이션 실행

```bash
# 모든 서비스 시작 (한 번에!)
docker-compose -f docker-compose.dev.yml up -d

# 로그 확인 (실행 상태 모니터링)
docker-compose -f docker-compose.dev.yml logs -f
```

### 4단계: 접속

**3분 정도 기다린 후:**

- **Frontend**: http://localhost:3000
- **Backend API**: http://localhost:8080
- **API 문서 (Swagger)**: http://localhost:8080/swagger-ui.html
- **PostgreSQL**: localhost:5432 (사용자: postgres, 비밀번호: postgres)

### 5단계: 정상 작동 확인

```bash
# Backend 헬스 체크
curl http://localhost:8080/actuator/health

# Frontend 헬스 체크
curl http://localhost:3000/health
```

---

## Makefile 사용 (더 간단하게!)

```bash
# 개발 환경 시작
make dev-up

# 로그 확인
make dev-logs

# 백엔드 로그만 확인
make dev-backend-logs

# 헬스 체크
make health-all

# 종료
make dev-down
```

---

## 자주 사용하는 명령어

### 서비스 재시작

```bash
# 전체 재시작
docker-compose -f docker-compose.dev.yml restart

# 백엔드만 재시작
docker-compose -f docker-compose.dev.yml restart backend

# 프론트엔드만 재시작
docker-compose -f docker-compose.dev.yml restart frontend
```

### 코드 변경 후 재빌드

```bash
# 백엔드 재빌드 및 재시작
docker-compose -f docker-compose.dev.yml up -d --build backend

# 프론트엔드 재빌드 및 재시작
docker-compose -f docker-compose.dev.yml up -d --build frontend
```

### 데이터베이스 접속

```bash
# PostgreSQL 셸 접속
docker exec -it dev-postgres psql -U postgres -d appdb

# 또는 Makefile 사용
make db-shell
```

### 로그 확인

```bash
# 전체 로그
docker-compose -f docker-compose.dev.yml logs -f

# 백엔드 로그만
docker-compose -f docker-compose.dev.yml logs -f backend

# 최근 100줄만
docker-compose -f docker-compose.dev.yml logs --tail=100 backend
```

### 완전히 정리하고 다시 시작

```bash
# 모든 컨테이너, 볼륨, 네트워크 삭제
docker-compose -f docker-compose.dev.yml down -v

# Docker 시스템 정리
docker system prune -af

# 다시 시작
docker-compose -f docker-compose.dev.yml up -d
```

---

## 트러블슈팅

### 포트가 이미 사용 중인 경우

**Windows:**
```powershell
# 포트 사용 중인 프로세스 확인
netstat -ano | findstr :8080
netstat -ano | findstr :3000

# 프로세스 종료 (PID 확인 후)
taskkill /PID <PID> /F
```

### Docker 컨테이너가 시작되지 않는 경우

```bash
# 컨테이너 상태 확인
docker ps -a

# 특정 컨테이너 로그 확인
docker logs dev-backend
docker logs dev-frontend

# 컨테이너 재시작
docker restart dev-backend
```

### 데이터베이스 연결 오류

```bash
# PostgreSQL 컨테이너 확인
docker ps | grep postgres

# PostgreSQL 로그 확인
docker logs dev-postgres

# PostgreSQL 재시작
docker restart dev-postgres

# 연결 테스트
docker exec -it dev-postgres psql -U postgres -c "SELECT 1"
```

---

## 다음 단계

개발 환경이 정상적으로 실행되었다면:

1. **코드 구조 이해하기**
   - [PROJECT_STRUCTURE.md](PROJECT_STRUCTURE.md) 읽기

2. **인프라 설계 이해하기**
   - [INFRASTRUCTURE_DESIGN.md](INFRASTRUCTURE_DESIGN.md) 읽기

3. **배포 프로세스 이해하기**
   - [DEPLOYMENT_GUIDE.md](DEPLOYMENT_GUIDE.md) 읽기

4. **개발 시작하기**
   - `feature/your-feature` 브랜치 생성
   - 코드 작성 및 테스트
   - `develop/be` 또는 `develop/fe`로 PR 생성

---

## 유용한 팁

### 1. VSCode에서 개발하기

```bash
# Backend (IntelliJ IDEA 권장)
# 또는 VSCode Extension Pack for Java 설치

# Frontend (VSCode 권장)
code frontend/
```

### 2. Hot Reload 설정

**Backend (Spring Boot DevTools):**
- `build.gradle`에 `spring-boot-devtools` 의존성 추가
- IDE에서 자동 빌드 활성화

**Frontend (React):**
- 이미 설정됨 (CRA 기본 기능)
- 코드 저장 시 자동 새로고침

### 3. 개발 중 유용한 명령어

```bash
# 실시간 로그 + 필터링
docker-compose logs -f | grep ERROR

# 컨테이너 내부 셸 접속
docker exec -it dev-backend bash
docker exec -it dev-frontend sh

# 리소스 사용량 모니터링
docker stats
```

---

## 도움이 필요하신가요?

- 전체 명령어 목록: `make help`
- 이슈 제기: GitHub Issues
- 팀 채널: Slack #dev-support
