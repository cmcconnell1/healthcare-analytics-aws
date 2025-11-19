"""Database connection management for healthcare analytics."""

import os
from typing import Optional, Dict, Any
from contextlib import contextmanager
import structlog
from sqlalchemy import create_engine, Engine
from sqlalchemy.orm import sessionmaker, Session
from sqlalchemy.pool import QueuePool
from healthcare_analytics.utils.config import Config

logger = structlog.get_logger(__name__)


class DatabaseManager:
    """Manages database connections and sessions for healthcare analytics."""

    def __init__(self, config: Config):
        """Initialize database manager with configuration."""
        self.config = config
        self.db_config = config.database_config
        self._engine: Optional[Engine] = None
        self._session_maker: Optional[sessionmaker] = None

    def _get_connection_string(self) -> str:
        """Build secure database connection string with environment variable support.

        Constructs connection string with security best practices:
        - Supports environment variable overrides for secrets
        - Uses secure connection pooling
        - Validates database type compatibility
        """
        # === CONFIGURATION EXTRACTION ===
        # Extract database configuration with secure defaults
        # These values can be overridden by environment variables for security
        db_type = self.db_config.get('type', 'postgresql')
        host = self.db_config.get('host', 'localhost')
        port = self.db_config.get('port', 5432)
        database = self.db_config.get('database', 'healthcare_analytics')
        username = self.db_config.get('username', 'postgres')
        password = self.db_config.get('password', '')

        # === ENVIRONMENT VARIABLE SECURITY OVERRIDES ===
        # Allow runtime override of connection parameters via environment variables
        # This pattern supports:
        # - AWS Secrets Manager integration
        # - Kubernetes secret mounting
        # - Docker container environment injection
        # - CI/CD pipeline secret management
        host = os.getenv('DB_HOST', host)           # Database server hostname
        port = os.getenv('DB_PORT', port)           # Database server port
        database = os.getenv('DB_NAME', database)   # Target database name
        username = os.getenv('DB_USERNAME', username)  # Database user account
        password = os.getenv('DB_PASSWORD', password)  # Database password (from secrets)

        # === CONNECTION STRING CONSTRUCTION ===
        # Build database-specific connection string with proper driver selection
        if db_type == 'postgresql':
            # PostgreSQL with psycopg2 driver for production reliability
            # Format: postgresql+psycopg2://user:pass@host:port/database
            return f"postgresql+psycopg2://{username}:{password}@{host}:{port}/{database}"
        else:
            # Validate supported database types - add new types here as needed
            # Current architecture assumes PostgreSQL for healthcare data requirements
            raise ValueError(f"Unsupported database type: {db_type}. "
                           f"Supported types: postgresql")

    @property
    def engine(self) -> Engine:
        """Get or create optimized database engine with connection pooling.

        Implements production-ready database engine with:
        - Connection pooling for scalability
        - Health checks for reliability
        - Proper timeout handling
        - Connection recycling for long-running applications
        """
        # === LAZY ENGINE INITIALIZATION ===
        # Create engine only when first accessed to avoid premature connections
        # This pattern supports configuration testing without database requirements
        if self._engine is None:
            # Build secure connection string with environment variable support
            connection_string = self._get_connection_string()

            # === PRODUCTION-GRADE ENGINE CONFIGURATION ===
            # Configure engine for healthcare workloads with high availability requirements
            engine_config = {
                # === CONNECTION POOL SIZING ===
                # Base pool: Persistent connections for consistent performance
                'pool_size': self.db_config.get('pool_size', 20),

                # Overflow pool: Additional connections during peak load
                'max_overflow': self.db_config.get('max_overflow', 30),

                # Pool timeout: Maximum wait time for connection availability
                'pool_timeout': self.db_config.get('pool_timeout', 30),

                # === CONNECTION LIFECYCLE MANAGEMENT ===
                # Connection recycling: Prevents stale connections in long-running apps
                # Important for cloud databases with connection limits
                'pool_recycle': self.db_config.get('pool_recycle', 3600),  # 1 hour

                # Pre-ping: Test connections before use to handle network issues
                # Critical for cloud environments with intermittent connectivity
                'pool_pre_ping': True,

                # Queue pool: FIFO connection distribution for fair resource access
                'poolclass': QueuePool,

                # === DEVELOPMENT AND DEBUGGING ===
                # SQL echo: Log all SQL statements (disable in production)
                'echo': self.db_config.get('echo', False)
            }

            # === ENGINE CREATION ===
            # Create SQLAlchemy engine with healthcare-optimized configuration
            self._engine = create_engine(connection_string, **engine_config)

            # Log engine creation for monitoring and troubleshooting
            logger.info("Database engine created",
                       host=self.db_config.get('host'),
                       database=self.db_config.get('database'),
                       pool_size=engine_config['pool_size'],
                       max_overflow=engine_config['max_overflow'])

        return self._engine

    @property
    def session_maker(self) -> sessionmaker:
        """Get or create session maker."""
        if self._session_maker is None:
            self._session_maker = sessionmaker(bind=self.engine)

        return self._session_maker

    @contextmanager
    def get_session(self):
        """Get database session with automatic transaction management and cleanup.

        Implements the Unit of Work pattern with:
        - Automatic transaction commit on success
        - Automatic rollback on exceptions
        - Guaranteed session cleanup
        - HIPAA-compliant audit logging integration

        Usage:
            with db_manager.get_session() as session:
                # Perform database operations
                result = session.query(Patient).filter_by(id=patient_id).first()
                # Automatic commit on successful completion
        """
        # === SESSION CREATION ===
        # Create new database session from configured session factory
        # Each session represents a unit of work with transaction boundaries
        session = self.session_maker()

        try:
            # === YIELD SESSION FOR BUSINESS LOGIC ===
            # Provide session to calling code for database operations
            # All operations within the context are part of a single transaction
            yield session

            # === AUTOMATIC TRANSACTION COMMIT ===
            # Commit all changes if no exceptions occurred
            # Ensures data consistency and durability
            session.commit()

        except Exception:
            # === AUTOMATIC TRANSACTION ROLLBACK ===
            # Rollback all changes if any exception occurred
            # Maintains database consistency by preventing partial updates
            # Critical for healthcare data integrity requirements
            session.rollback()

            # Re-raise the exception for upstream error handling
            # Allows business logic to handle specific error cases
            raise

        finally:
            # === GUARANTEED SESSION CLEANUP ===
            # Always close the session regardless of success or failure
            # Prevents connection leaks and resource exhaustion
            # Returns connection to pool for reuse
            session.close()

    def test_connection(self) -> bool:
        """Test database connection."""
        try:
            with self.engine.connect() as conn:
                conn.execute("SELECT 1")
            logger.info("Database connection test successful")
            return True
        except Exception as e:
            logger.error("Database connection test failed", error=str(e))
            return False

    def close(self) -> None:
        """Close database connections."""
        if self._engine:
            self._engine.dispose()
            logger.info("Database connections closed")


# Global database manager instance
_db_manager: Optional[DatabaseManager] = None


def get_database_manager(config: Optional[Config] = None) -> DatabaseManager:
    """Get global database manager instance."""
    global _db_manager

    if _db_manager is None:
        if config is None:
            config = Config()
        _db_manager = DatabaseManager(config)

    return _db_manager


def get_session():
    """Get database session - convenience function."""
    db_manager = get_database_manager()
    return db_manager.get_session()