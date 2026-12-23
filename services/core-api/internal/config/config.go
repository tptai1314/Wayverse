package config

import (
	"os"
	"strconv"
	"time"
)

type Config struct {
	AppEnv              string
	Port                string
	DatabaseURL         string
	DBMaxConns          int32
	DBMinConns          int32
	DBMaxConnLifetime   time.Duration
	DBMaxConnIdleTime   time.Duration
	DBHealthCheckPeriod time.Duration
	RedisURL            string
	S3Endpoint          string
	DefaultOrgID        string
}

func Load() Config {
	return Config{
		AppEnv:              getEnv("APP_ENV", "local"),
		Port:                getEnv("PORT", "8080"),
		DatabaseURL:         getEnv("DATABASE_URL", "postgres://wayverse_app:wayverse_app_dev_pass@localhost:5432/digitaltwin?sslmode=disable"),
		DBMaxConns:          int32(getEnvInt("DB_MAX_CONNS", 20)),
		DBMinConns:          int32(getEnvInt("DB_MIN_CONNS", 2)),
		DBMaxConnLifetime:   getEnvDuration("DB_MAX_CONN_LIFETIME", 30*time.Minute),
		DBMaxConnIdleTime:   getEnvDuration("DB_MAX_CONN_IDLE_TIME", 5*time.Minute),
		DBHealthCheckPeriod: getEnvDuration("DB_HEALTH_CHECK_PERIOD", 1*time.Minute),
		RedisURL:            getEnv("REDIS_URL", "redis://localhost:6379/0"),
		S3Endpoint:          getEnv("S3_ENDPOINT", "http://localhost:9000"),
		DefaultOrgID:        getEnv("DEFAULT_ORG_ID", "00000000-0000-0000-0000-000000000001"),
	}
}

func getEnv(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}

func getEnvInt(key string, fallback int) int {
	if v := os.Getenv(key); v != "" {
		if parsed, err := strconv.Atoi(v); err == nil && parsed > 0 {
			return parsed
		}
	}
	return fallback
}

func getEnvDuration(key string, fallback time.Duration) time.Duration {
	if v := os.Getenv(key); v != "" {
		if parsed, err := time.ParseDuration(v); err == nil && parsed > 0 {
			return parsed
		}
	}
	return fallback
}
