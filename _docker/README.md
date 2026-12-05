# Docker and AWS ECS

One image serves every deployment mode. nginx listens on 8000 and proxies to
the Nitro server on 127.0.0.1:3000; supervisord runs both. The mode is set per
ECS service through `DEPLOYMENT_MODE` and `JOB_QUEUE_ENABLED`.

| Path | What it is |
| --- | --- |
| `app/production/Dockerfile` | The image. Build context is the repository root. |
| `app/nginx/` | nginx config: ALB real IP, rate limits, static assets, the health check. |
| `app/supervisord.conf`, `app/start-*.sh` | Process supervision and the shutdown drain. |
| `app/production/docker-compose.yml` | Runs the image locally against `postgres/`. |
| `build-prod.sh`, `exec-prod.sh` | Build the image; run it with compose. |
| `aws/` | CloudFormation templates, ECR push, task definitions, the `db upgrade` task, deploy, and the one-time setup scripts. |

## Run the Image Locally

```sh
./postgres/postgres.sh up -d
./_docker/build-prod.sh
./_docker/exec-prod.sh up                      # all-in-one on http://localhost:8000
DEPLOYMENT_MODE=frontend JOB_QUEUE_ENABLED=false ./_docker/exec-prod.sh up
DEPLOYMENT_MODE=admin ./_docker/exec-prod.sh up
```

## Deploy to ECS

Copy `aws/aws.env.example` to `aws/aws.env` (gitignored) and fill it in. The
scripts use `AWS_PROFILE` from that file (`osu`), and refuse to run if the
profile's account does not match `AWS_ACCOUNT_ID`.

```sh
DOCKER_PLATFORM=linux/arm64 ./_docker/build-prod.sh   # native on Apple silicon
./_docker/aws/push.sh       # ECR: <repo>:app-<git sha>
./_docker/aws/deploy.sh     # register task defs, db upgrade, roll admin then app
```

`deploy.sh` renders both task definitions with
`aws/render-task-definitions.mjs`, runs `aws/migrate.sh` (a one-off task from
the new admin revision running `modulus db upgrade`), and only then updates the
services. `push.sh` refuses an image that is not arm64, and both scripts
refuse builds with uncommitted changes (`-dirty`).

## What the AWS Side Needs

The scripts deploy into existing infrastructure; they do not create it. Four
CloudFormation stacks create all of it:

| Stack | Template | Lifetime | What it holds |
| --- | --- | --- | --- |
| `math-shared-alb` | `aws/math-shared-alb.yaml` | Shared, long-lived | The department's internet-facing ALB, its security group, the HTTP to HTTPS redirect, and an HTTPS listener whose default certificate answers 404. No application routing; exports the listener ARN, security group ID and DNS name. |
| `ses-modulus-learning-org` | `aws/ses-domain.yaml` | Shared, long-lived | The SES identity for the parent domain (`modulus-learning.org`): Easy DKIM and a custom MAIL FROM (`mail.modulus-learning.org`). One stack per domain; the identity is retained if the stack is deleted. Other projects can send from it. |
| `osu-modulus` | `aws/osu-modulus.yaml` | This installation | ECR, the cluster with its Graviton Auto Scaling group and capacity provider, IAM roles, the application secret (created empty), log groups, the ACM certificate, the `app` and `admin` target groups and host-header rules (priorities 100-199) on the shared ALB, and the installation's mail: its own SES identity (`osu.modulus-learning.org`, MAIL FROM `mail.osu.modulus-learning.org`), the `osu-modulus` configuration set as that identity's default, bounce, complaint and reject notifications to an SNS topic with an email subscription, and the IAM user for SES SMTP. |
| `osu-modulus-db` | `aws/osu-modulus-db.yaml` | This installation | Aurora PostgreSQL 18 Serverless v2 (0.5-4 ACU by default), one writer instance, a parameter group that forces TLS, a security group admitting only the container instances, the PostgreSQL log group, and an RDS-managed master password in Secrets Manager. Storage is encrypted, automated backups are kept 7 days, deletion protection is on, and deleting the stack takes a final snapshot. |

`deploy.sh` creates the two ECS services on the first deploy and updates them
afterwards; no stack owns them. Create the stacks in the order above. Tear
down in reverse: `osu-modulus-db` first (its security group references the
instances' group, and deletion protection has to be turned off before the
cluster can go), then `osu-modulus`; the two shared stacks stay. Deleting
`osu-modulus` keeps its ECR repository, the application secret and its KMS
key, and the SES identity, so the images, the LTI keys that Canvas
registrations depend on, and the verified domain survive a rebuild.

```sh
aws cloudformation deploy --profile osu --region us-east-2 \
  --stack-name math-shared-alb --template-file _docker/aws/math-shared-alb.yaml \
  --parameter-overrides DefaultCertificateDomain=<hostname> \
    VpcId=<vpc> SubnetIds=<subnet>,<subnet>,<subnet>
aws cloudformation deploy --profile osu --region us-east-2 \
  --stack-name ses-modulus-learning-org --template-file _docker/aws/ses-domain.yaml \
  --parameter-overrides Domain=modulus-learning.org MailFromDomain=mail.modulus-learning.org
aws cloudformation deploy --profile osu --region us-east-2 \
  --stack-name osu-modulus --template-file _docker/aws/osu-modulus.yaml \
  --capabilities CAPABILITY_NAMED_IAM \
  --parameter-overrides VpcId=<vpc> SubnetIds=<subnet>,<subnet>,<subnet>
aws cloudformation deploy --profile osu --region us-east-2 \
  --stack-name osu-modulus-db --template-file _docker/aws/osu-modulus-db.yaml \
  --parameter-overrides VpcId=<vpc> SubnetIds=<subnet>,<subnet>,<subnet> \
    AppSecurityGroupId=<osu-modulus InstanceSecurityGroupId output>
```

We created and updated these stacks with change sets, reviewing each change set
before executing it; `aws cloudformation deploy --no-execute-changeset` does the
same. Check templates with `cfn-lint` first, but it does not catch everything:
an RDS maintenance window must name the day at both ends
(`sun:08:30-sun:09:30`).

### DNS

DNS for `modulus-learning.org` is at Cloudflare, not Route 53. Add every record
as DNS-only (unproxied):

- **Certificates:** each stack with a certificate waits until its ACM
  validation CNAMEs (in the stack events, or `aws acm describe-certificate`)
  exist. Keep them; ACM renews against them.
- **Hostnames:** `APP_HOST` and `ADMIN_HOST` as CNAMEs to the ALB's DNS name
  (the `math-shared-alb` output `DnsName`).
- **Mail, for each SES identity:** the three DKIM CNAMEs, the MAIL FROM MX and
  SPF TXT records (all in the stack outputs). The identity cannot send until
  DKIM verifies.
- **DMARC:** one TXT record at `_dmarc.modulus-learning.org`
  (`v=DMARC1; p=none;` to start with). It is not in any stack, and it covers
  `osu.modulus-learning.org` too, which has no record of its own.
- **Inbound mail:** SES only sends. `info@modulus-learning.org` (the SES
  production-access contact and the notification subscriber) is forwarded with
  Cloudflare Email Routing, which adds its own MX and SPF records at the apex.

### In detail

- **ECR repository** `ECR_REPOSITORY`.
- **ECS cluster** on the EC2 launch type: an Auto Scaling group of Graviton
  instances (for example `t4g`, `m7g`, `c7g`) from the ECS-optimized Amazon
  Linux 2023 ARM64 AMI, as a capacity provider (`ECS_CAPACITY_PROVIDER`). The
  launch template reads the AMI's public SSM parameter so new instances pick up
  the current recommended image:
  `/aws/service/ecs/optimized-ami/amazon-linux-2023/arm64/recommended/image_id`.
  The instances' user data joins the cluster with
  `echo ECS_CLUSTER=<cluster> >> /etc/ecs/ecs.config`. Size instance memory
  for the tasks' `TASK_MEMORY` plus a rolling deploy's extra app task. The
  instance role includes `AmazonSSMManagedInstanceCore`: there is no SSH, and
  Session Manager is how an operator reaches the private network (see below).
- **Two services** from the rendered task definitions (bridge networking,
  dynamic host ports, constrained to arm64 instances):
  - **App** (`osu-modulus-app`, `DEPLOYMENT_MODE=frontend`): learner pages,
    LTI and agent endpoints, behind `APP_HOST`. Scale as needed.
  - **Admin** (`osu-modulus-admin`, `DEPLOYMENT_MODE=admin`): admin UI and the
    background jobs, behind `ADMIN_HOST`. Run exactly one task, with
    deployment `minimumHealthyPercent=0` and `maximumPercent=100`, so two job
    runners never overlap.
- **Task definitions** are not committed. `deploy.sh` renders them to
  `aws/.rendered/` (gitignored: they contain ARNs) and registers them; ECS keeps
  every revision (`osu-modulus-app:1`, `:2`, ...). Rolling back means updating
  a service to an earlier revision.
- **ALB** terminating TLS, with one target group per service of target type
  `instance`; ECS registers each task's dynamic host port (container port
  8000). The instances' security group admits the ALB on the ephemeral range
  (32768-65535). Health check: `GET /routes/elb-status`, expecting 200.
- **Secrets Manager** secret `SECRET_ARN`: one JSON object with the 15 keys
  listed in `render-task-definitions.mjs`. Scripts fill it (next section), so
  values never have to be pasted anywhere: `POSTGRES_CONNECTION_STRING` from
  `db-setup.sh`, `SMTP_USER` and `SMTP_PASSWORD` from `smtp-credentials.sh`, and
  the rest from `app-secrets.sh`. The admin task receives the first 11; the
  four `OAUTH_*` keys go to the app task only. `S3_*` and `OAUTH_*` are empty
  for now: nothing uses S3 yet, and sign-in with GitHub or Google waits for the
  final domain, but the configuration schema requires the keys to exist. For
  the same reason `S3_BUCKET` and `S3_CDN_DOMAIN` in `aws.env` are
  placeholders: no bucket or CDN exists.
- **IAM**: the task execution role needs ECR pull, CloudWatch Logs (including
  `logs:CreateLogGroup`), and `secretsmanager:GetSecretValue` on the secret.
  The container instances need `AmazonEC2ContainerServiceforEC2Role` and
  `AmazonSSMManagedInstanceCore`. The SMTP user may only call
  `ses:SendRawEmail` on the installation's identity and configuration set.
- **Mail** goes out through SES SMTP (`SMTP_HOST`, port 465, TLS) from
  `SYSTEM_EMAIL_FROM_ADDRESS` on `osu.modulus-learning.org`. The app's SMTP
  client cannot pick a configuration set, so the identity has
  `osu-modulus` as its default; that is what sends bounce and complaint
  notifications to the SNS topic and adds addresses to the suppression list.
  The account needs SES production access (granted for this account, 50,000
  messages a day). The intended long-term change is for upstream Modulus to send
  through the SES API with the task role, after which the SMTP user can go.
- **Database**: the application connects as its own login role,
  `osu_modulus_app`, which owns the `osu_modulus` database and its `public`
  schema; the RDS master user is only for setup. The connection string uses
  `sslmode=verify-full` (node-postgres treats `require` the same way), so the
  image ships the RDS global CA bundle
  (`app/rds-global-bundle.pem`, loaded through `NODE_EXTRA_CA_CERTS`). The
  cluster is not publicly accessible.

## First-Time Setup

These are the steps that brought the installation up, in an order that
satisfies their dependencies, with the script that did each one. (The actual
sequence differed slightly: the ALB and `osu-modulus` stacks came first, and
mail was added to `osu-modulus` later as a stack update.) Every script
under `aws/` sources `aws/lib.sh`, which loads `aws/aws.env` and refuses to run
if the profile's account does not match `AWS_ACCOUNT_ID`. Sign in first with
`aws login --region us-east-2 --profile osu` (sessions last 12 hours). The
scripts read and write the secrets themselves, in a private temporary
directory that is removed on exit, and print key names, never values.

1. **Shared stacks.** Create `math-shared-alb` and `ses-modulus-learning-org`,
   and add their DNS records.
2. **Installation stack.** Create `osu-modulus` and add the certificate,
   hostname and mail DNS records. Then copy `aws/aws.env.example` to
   `aws/aws.env` and fill it in from the stack's outputs (`ExecutionRoleArn`,
   `TaskRoleArn`, `SecretArn`, `CapacityProviderName`, `AppTargetGroupArn`,
   `AdminTargetGroupArn`); every later step reads it.
3. **Mail checks.** Confirm the subscription email SNS sends to the
   notification address. Once DKIM shows as verified
   (`aws sesv2 get-email-identity`), send a message from the identity to
   yourself and one to the SES mailbox simulator
   (`bounce@simulator.amazonses.com`) with `aws sesv2 send-email`: the first
   should pass DKIM, SPF and DMARC in the received headers, and the second
   should produce a bounce notification email.
4. **SES production access.** Request it once per account and Region (the
   console's account dashboard, or `aws sesv2 put-account-details`). Until it
   is granted, SES delivers only to verified addresses.
5. **SMTP credential.**
   `./_docker/aws/smtp-credentials.sh --test-to <address>` creates an access
   key for the SMTP user, derives the SES SMTP password from it, sends a test
   message, and only then writes `SMTP_USER` and `SMTP_PASSWORD` into the
   secret. If any step fails, it deletes the new key. It reads `SMTP_HOST`,
   `SMTP_PORT` and `SYSTEM_EMAIL_FROM_ADDRESS` from `aws.env`.
6. **Database stack.** Create `osu-modulus-db`, with `AppSecurityGroupId` set to
   the `osu-modulus` output `InstanceSecurityGroupId`. The cluster and its
   writer take several minutes to become available.
7. **Database setup.** `./_docker/aws/db-setup.sh` (through the tunnel, below)
   creates the `osu_modulus_app` role with a generated password, makes it owner
   of the database and schema, writes `POSTGRES_CONNECTION_STRING` into the
   secret, checks that the server certificate verifies against the bundled RDS
   CA for the cluster's real hostname, and runs `modulus db init` unless the
   schema is already current. It is safe to run again.
8. **Application keys.** `./_docker/aws/app-secrets.sh` runs
   `modulus keys generate` and adds `SESSION_SECRET`, the API JWT key pair and
   the LTI key set, plus the empty `S3_*` and `OAUTH_*` placeholders. It adds
   only keys that are missing and never replaces one: Canvas registrations hold
   the LTI public key, so regenerating it breaks them. To replace a value on
   purpose, remove the key from the secret first.
9. **First administrator.**
   `./_docker/aws/admin-user-create.sh --email <address> --given-name <name>`
   (through the tunnel; `--family-name` is optional) runs
   `modulus admin create`, which prompts for the password on your terminal; the
   account gets the Manager role.
10. **Deploy.** Verify the build first (lint, typecheck, CSS guard, build, and
   booting the image in each mode; the `verify` skill lists the steps). Then
   build, push and deploy as in [Deploy to ECS](#deploy-to-ecs), from a pushed
   `main`. The first `deploy.sh` creates both services. Check
   `https://<APP_HOST>/routes/elb-status` and
   `https://<ADMIN_HOST>/routes/elb-status`: they report
   `"mode":"frontend","jobs":false` and `"mode":"admin","jobs":true`. Then sign
   in at `https://<ADMIN_HOST>/admin/sign-in`, and register a learner account on
   `APP_HOST` to confirm the verification email arrives.

Registering the tool in Canvas comes after this and needs OSU's Canvas
administrators.

### Later changes

- **A new release:** build, push, deploy. `deploy.sh` runs the database
  upgrade before it touches the services and stops if the upgrade fails.
- **Rolling back:** update each service to its previous task definition
  revision (`aws ecs update-service --task-definition <family>:<revision>`).
  A release script that has been applied to the database is not undone.
- **Rotating the SMTP credential:** run `smtp-credentials.sh` again (the IAM
  user can hold two keys), deploy so the tasks read the new secret, then delete
  the old key with the command the script printed.
- **Changing a secret value:** tasks read the secret when they start, so a
  change takes effect at the next deploy or task restart.
- **OAuth sign-in:** put the client IDs and secrets in the four `OAUTH_*` keys
  once the final domain is settled, and redeploy.

### Reaching the database through Session Manager

The cluster has no public endpoint and its security group admits only the
container instances, so the setup scripts reach it by port forwarding through
one of those instances with AWS Systems Manager Session Manager. No SSH, bastion
host or extra ingress rule is involved: the instance's SSM agent opens the
connection to the database from inside the VPC.

You need the Session Manager plugin for the AWS CLI (AWS publishes
installers; on macOS, Homebrew has it as the `session-manager-plugin` cask),
the PostgreSQL client tools `psql` and `pg_isready`, `python3`, Node, and
`pnpm install` done in this repository, since the scripts run the `modulus`
command from `node_modules`. `db-setup.sh` and `admin-user-create.sh` find a running
container instance, open the tunnel on local port 15432 (`LOCAL_PORT` changes
it), and close it when they exit. By hand, it is:

```sh
aws ec2 describe-instances --profile osu --region us-east-2 \
  --filters Name=tag:aws:autoscaling:groupName,Values=osu-modulus-ecs \
    Name=instance-state-name,Values=running \
  --query 'Reservations[].Instances[].InstanceId' --output text
aws ssm start-session --profile osu --region us-east-2 \
  --target <container instance ID> \
  --document-name AWS-StartPortForwardingSessionToRemoteHost \
  --parameters host=<WriterEndpoint>,portNumber=5432,localPortNumber=15432
```

`<WriterEndpoint>` is an output of the `osu-modulus-db` stack. The database is
then at `localhost:15432` until the session ends. Two things
differ from connecting directly:

- **TLS hostname.** The server certificate names the cluster endpoint, not
  `localhost`. `psql` and the `modulus` command connect with libpq-style
  `sslmode=require` (in a URL for node-postgres:
  `?uselibpqcompat=true&sslmode=require`), which encrypts without checking
  the hostname. `db-setup.sh` then checks the certificate chain and the real
  hostname separately, so the `verify-full` setting the app uses is known to
  work.
- **Credentials.** `db-setup.sh` signs in as the master user with the
  RDS-managed secret (the stack output `MasterSecretArn`). `admin-user-create.sh`
  takes the application's connection string from the application secret and
  points it at the tunnel.

## Shutdown Timing

ECS sends SIGTERM, then waits the container's `stopTimeout` (which overrides
the agent's 30 s `ECS_CONTAINER_STOP_TIMEOUT`) before SIGKILL. supervisord gives
Node up to 80 s (`stopwaitsecs`); the app drains jobs for up to 70 s
(`SHUTDOWN_DRAIN_SECONDS`) so an in-flight score submission (60 s timeout) can
finish, and Nitro closes HTTP after 25 s. The admin task definition therefore
sets `stopTimeout` to 90 s; the frontend, which runs no jobs, uses 30 s.
