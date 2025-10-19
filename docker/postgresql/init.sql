-- PostgreSQL Initialization Script
-- This script runs automatically when the PostgreSQL container is first created

-- Create application user (if not exists)
DO
$$
BEGIN
   IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'appuser') THEN
      CREATE ROLE appuser WITH LOGIN PASSWORD 'change_me_in_production';
   END IF;
END
$$;

-- Create application database (if not exists)
SELECT 'CREATE DATABASE appdb OWNER appuser ENCODING ''UTF8'''
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'appdb')\gexec

-- Grant privileges
GRANT ALL PRIVILEGES ON DATABASE appdb TO appuser;

-- Connect to appdb
\c appdb

-- Create schema
CREATE SCHEMA IF NOT EXISTS app AUTHORIZATION appuser;

-- Set search path
ALTER DATABASE appdb SET search_path TO app, public;

-- Enable extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pg_trgm";

-- Create sample table (optional)
CREATE TABLE IF NOT EXISTS app.users (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    username VARCHAR(50) UNIQUE NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Create indexes
CREATE INDEX IF NOT EXISTS idx_users_email ON app.users(email);
CREATE INDEX IF NOT EXISTS idx_users_username ON app.users(username);

-- Insert sample data (development only)
INSERT INTO app.users (username, email)
VALUES
    ('admin', 'admin@example.com'),
    ('test_user', 'test@example.com')
ON CONFLICT (username) DO NOTHING;

-- Grant permissions to appuser
GRANT ALL PRIVILEGES ON SCHEMA app TO appuser;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA app TO appuser;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA app TO appuser;

-- Default privileges for future tables
ALTER DEFAULT PRIVILEGES IN SCHEMA app GRANT ALL ON TABLES TO appuser;
ALTER DEFAULT PRIVILEGES IN SCHEMA app GRANT ALL ON SEQUENCES TO appuser;

-- Success message
SELECT 'Database initialized successfully!' AS status;
