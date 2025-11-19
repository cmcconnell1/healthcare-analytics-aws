# Healthcare Analytics Platform - Architecture Diagrams

This document contains Mermaid diagrams illustrating the architecture of the Healthcare Analytics Platform across different environments.

## Local Development Environment

The local development environment uses Docker Compose to provide a complete healthcare analytics stack without AWS dependencies.

```mermaid
graph TB
    subgraph "Local Development Environment"
        subgraph "Host Machine"
            Browser[Web Browser]
            IDE[Development IDE]
            Git[Git Repository]
        end

        subgraph "Docker Compose Stack"
            subgraph "Application Layer"
                App[Healthcare Analytics App<br>Port: 8000]
                Jupyter[Jupyter Lab<br>Port: 8888]
                CLI[CLI Interface]
            end

            subgraph "Data Storage"
                PostgreSQL[(PostgreSQL DB<br>Port: 5432)]
                MinIO[MinIO S3 Compatible<br>Port: 9000/9001]
                Redis[(Redis Cache<br>Port: 6379)]
            end

            subgraph "Monitoring Stack"
                Grafana[Grafana Dashboard<br>Port: 3000]
                Prometheus[Prometheus<br>Port: 9090]
            end

            subgraph "Data Processing"
                Dask[Dask Workers]
                DataProcessor[Data Processors]
            end
        end

        subgraph "Synthetic Data"
            Claims[Synthetic Claims Data]
            Patients[Synthetic Patient Data]
            Providers[Synthetic Provider Data]
        end
    end

    %% Connections
    Browser --> App
    Browser --> Jupyter
    Browser --> Grafana
    IDE --> Git
    IDE --> App

    App --> PostgreSQL
    App --> MinIO
    App --> Redis
    Jupyter --> PostgreSQL
    Jupyter --> MinIO
    DataProcessor --> PostgreSQL
    DataProcessor --> MinIO

    Dask --> DataProcessor
    Prometheus --> App
    Prometheus --> PostgreSQL
    Grafana --> Prometheus

    Claims --> MinIO
    Patients --> PostgreSQL
    Providers --> PostgreSQL

    %% Styling
    classDef application fill:#e1f5fe
    classDef database fill:#f3e5f5
    classDef monitoring fill:#e8f5e8
    classDef synthetic fill:#fff3e0

    class App,Jupyter,CLI application
    class PostgreSQL,MinIO,Redis database
    class Grafana,Prometheus monitoring
    class Claims,Patients,Providers synthetic
```

### Local Environment Data Flow

```mermaid
sequenceDiagram
    participant Dev as Developer
    participant Jupyter as Jupyter Lab
    participant App as Healthcare App
    participant DB as PostgreSQL
    participant S3 as MinIO S3
    participant Cache as Redis

    Dev->>Jupyter: Start data exploration
    Jupyter->>DB: Load synthetic patient data
    DB-->>Jupyter: Return patient records

    Jupyter->>S3: Load synthetic claims files
    S3-->>Jupyter: Return claims data

    Jupyter->>App: Process claims pipeline
    App->>DB: Validate and transform data
    App->>Cache: Cache processed results
    App->>S3: Store processed datasets

    App-->>Jupyter: Return processing results
    Jupyter-->>Dev: Display analytics dashboard

    Note over Dev,Cache: All data is synthetic and HIPAA-safe
```

## AWS Cloud Environment Architecture

The cloud environment supports dev, staging, and production deployments with HIPAA-compliant infrastructure.

```mermaid
graph TB
    subgraph "AWS Cloud Environment"
        subgraph "GitHub Actions CI/CD"
            GA[GitHub Actions<br>OIDC Authentication]
            Secrets[GitHub Secrets]
        end

        subgraph "AWS Account"
            subgraph "IAM & Security"
                OIDC[OIDC Provider]
                Roles[Environment IAM Roles]
                KMS[KMS Encryption Keys]
                SecretsManager[AWS Secrets Manager]
            end

            subgraph "Networking - VPC"
                VPC[Healthcare Analytics VPC]
                PrivateSubnet1[Private Subnet AZ-1]
                PrivateSubnet2[Private Subnet AZ-2]
                PublicSubnet1[Public Subnet AZ-1]
                PublicSubnet2[Public Subnet AZ-2]
                NAT[NAT Gateway]
                IGW[Internet Gateway]
            end

            subgraph "Data Storage"
                RDS[(RDS PostgreSQL<br>Multi-AZ)]
                S3Data["S3 Data Lake<br>healthcare-data-env"]
                S3Scripts["S3 Scripts<br>healthcare-scripts-env"]
                S3Temp["S3 Temp<br>healthcare-temp-env"]
                S3Logs["S3 Logs<br>healthcare-logs-env"]
            end

            subgraph "Data Processing"
                Glue[AWS Glue ETL Jobs]
                Athena[Amazon Athena]
                GlueDB[Glue Data Catalog]
            end

            subgraph "Monitoring & Compliance"
                CloudWatch[CloudWatch Logs & Metrics]
                CloudTrail[CloudTrail Audit Logs]
                Config[AWS Config]
                GuardDuty[GuardDuty Security]
            end

            subgraph "State Management"
                TerraformState["S3 Terraform State<br>healthcare-terraform-state-env"]
                DynamoDB[(DynamoDB State Locks<br>healthcare-terraform-locks)]
            end
        end

        subgraph "Data Sources"
            Healthcare[Healthcare Data Sources<br>SFTP/API]
            Synthetic[Synthetic Data Generator<br>Dev/Test Only]
        end
    end

    %% Connections
    GA --> OIDC
    OIDC --> Roles
    GA --> TerraformState
    GA --> DynamoDB

    Roles --> RDS
    Roles --> S3Data
    Roles --> Glue

    RDS --> PrivateSubnet1
    RDS --> PrivateSubnet2
    Glue --> PrivateSubnet1
    Glue --> PrivateSubnet2

    S3Data --> Glue
    Glue --> GlueDB
    Athena --> GlueDB
    Athena --> S3Data

    Healthcare --> S3Data
    Synthetic --> S3Data

    KMS --> RDS
    KMS --> S3Data
    SecretsManager --> RDS

    CloudWatch --> Glue
    CloudWatch --> RDS
    CloudTrail --> S3Logs
    Config --> CloudWatch
    GuardDuty --> CloudWatch

    %% Styling
    classDef aws fill:#ff9900,color:#000
    classDef security fill:#ff5722,color:#fff
    classDef data fill:#2196f3,color:#fff
    classDef processing fill:#4caf50,color:#fff
    classDef monitoring fill:#9c27b0,color:#fff
    classDef cicd fill:#607d8b,color:#fff

    class VPC,PrivateSubnet1,PrivateSubnet2,PublicSubnet1,PublicSubnet2,NAT,IGW aws
    class OIDC,Roles,KMS,SecretsManager,CloudTrail,Config,GuardDuty security
    class RDS,S3Data,S3Scripts,S3Temp,S3Logs,GlueDB data
    class Glue,Athena processing
    class CloudWatch monitoring
    class GA,Secrets cicd
```

### Cloud Environment Data Processing Flow

```mermaid
flowchart TD
    subgraph "Data Ingestion"
        Source[Healthcare Data Sources]
        SFTP[Secure SFTP Transfer]
        Landing[S3 Landing Zone]
    end

    subgraph "Data Validation & Processing"
        Validator[Data Quality Validator]
        Encrypt[Encryption & PHI Detection]
        Transform[Glue ETL Transformation]
        Catalog[Glue Data Catalog Update]
    end

    subgraph "Data Storage & Analytics"
        Processed[S3 Processed Zone]
        Database[(RDS PostgreSQL)]
        Athena[Amazon Athena Queries]
        Reports[Analytics Reports]
    end

    subgraph "Compliance & Monitoring"
        Audit[CloudTrail Audit Logs]
        Monitor[CloudWatch Monitoring]
        Alert[HIPAA Compliance Alerts]
    end

    Source --> SFTP
    SFTP --> Landing
    Landing --> Validator
    Validator --> Encrypt
    Encrypt --> Transform
    Transform --> Catalog
    Transform --> Processed
    Transform --> Database

    Processed --> Athena
    Database --> Athena
    Athena --> Reports

    Transform --> Audit
    Database --> Monitor
    Monitor --> Alert

    classDef source fill:#e3f2fd
    classDef process fill:#f3e5f5
    classDef storage fill:#e8f5e8
    classDef compliance fill:#fff3e0

    class Source,SFTP,Landing source
    class Validator,Encrypt,Transform,Catalog process
    class Processed,Database,Athena,Reports storage
    class Audit,Monitor,Alert compliance
```

## Environment-Specific Configurations

```mermaid
graph LR
    subgraph "Development Environment"
        DevConfig[Cost-Optimized Config]
        DevDB[db.t3.micro]
        DevGlue[2 Glue Workers]
        DevMonitoring[Basic Monitoring]
        DevData[Synthetic Data Only]
    end

    subgraph "Staging Environment"
        StageConfig[Production-Like Config]
        StageDB[db.r6g.large]
        StageGlue[5 Glue Workers]
        StageMonitoring[Full Monitoring]
        StageData[Synthetic + Limited Real Data]
    end

    subgraph "Production Environment"
        ProdConfig[High-Availability Config]
        ProdDB[db.r6g.xlarge Multi-AZ]
        ProdGlue[10+ Glue Workers]
        ProdMonitoring[Complete Monitoring + Alerting]
        ProdData[Real PHI Data with BAA]
    end

    DevConfig --> DevDB
    DevConfig --> DevGlue
    DevConfig --> DevMonitoring
    DevConfig --> DevData

    StageConfig --> StageDB
    StageConfig --> StageGlue
    StageConfig --> StageMonitoring
    StageConfig --> StageData

    ProdConfig --> ProdDB
    ProdConfig --> ProdGlue
    ProdConfig --> ProdMonitoring
    ProdConfig --> ProdData

    classDef dev fill:#e1f5fe
    classDef stage fill:#f3e5f5
    classDef prod fill:#ffebee

    class DevConfig,DevDB,DevGlue,DevMonitoring,DevData dev
    class StageConfig,StageDB,StageGlue,StageMonitoring,StageData stage
    class ProdConfig,ProdDB,ProdGlue,ProdMonitoring,ProdData prod
```

## Security and Compliance Architecture

```mermaid
graph TB
    subgraph "HIPAA Compliance Framework"
        subgraph "Administrative Safeguards"
            RBAC[Role-Based Access Control]
            Training[Security Training]
            Incident[Incident Response]
            Audit[Regular Audits]
        end

        subgraph "Physical Safeguards"
            AWS_DC[AWS Data Center Security]
            Device[Device Controls]
            Media[Media Controls]
        end

        subgraph "Technical Safeguards"
            Encryption[Encryption at Rest/Transit]
            Access[Access Controls]
            Integrity[Data Integrity]
            Transmission[Secure Transmission]
        end
    end

    subgraph "Implementation"
        subgraph "AWS Security Services"
            IAM[AWS IAM]
            KMS[AWS KMS]
            CloudTrail[AWS CloudTrail]
            Config[AWS Config]
            GuardDuty[AWS GuardDuty]
        end

        subgraph "Application Security"
            TLS[TLS 1.2+ Encryption]
            Secrets[Secrets Management]
            Logging[Audit Logging]
            Validation[Input Validation]
        end

        subgraph "Data Protection"
            Classification[Data Classification]
            Masking[Data Masking]
            Retention[Retention Policies]
            Deletion[Secure Deletion]
        end
    end

    %% Compliance mappings
    RBAC --> IAM
    Encryption --> KMS
    Encryption --> TLS
    Audit --> CloudTrail
    Access --> IAM
    Integrity --> Config

    %% Security flow
    Classification --> Masking
    Masking --> Encryption
    Secrets --> Validation
    Logging --> CloudTrail

    classDef admin fill:#e3f2fd
    classDef physical fill:#f3e5f5
    classDef technical fill:#e8f5e8
    classDef aws fill:#fff3e0
    classDef app fill:#fce4ec
    classDef data fill:#f1f8e9

    class RBAC,Training,Incident,Audit admin
    class AWS_DC,Device,Media physical
    class Encryption,Access,Integrity,Transmission technical
    class IAM,KMS,CloudTrail,Config,GuardDuty aws
    class TLS,Secrets,Logging,Validation app
    class Classification,Masking,Retention,Deletion data
```

These diagrams provide a comprehensive view of the Healthcare Analytics Platform architecture across local development and cloud environments, showing the data flow, security measures, and environment-specific configurations.