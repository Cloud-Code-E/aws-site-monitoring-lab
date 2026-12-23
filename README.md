# AWS Site Monitoring Lab

**Can a site stop reporting while the receiver is still healthy?** This lab separates two signals. An Application Load Balancer (ALB) probes the receiver with `GET /health`. A CloudWatch alarm watches for successful `POST /heartbeat` requests from a simulated remote site.

I built the infrastructure with Terraform in `us-east-1` and traced a message from a Windows laptop to the system log on a private Linux instance. During a sender interruption, Amazon SNS delivered both the outage and recovery emails.

## Architecture

```mermaid
flowchart TD
  site["Home lab · PowerShell sender"]
  subgraph vpc["VPC · 10.42.0.0/16"]
    alb["Internet-facing ALB · two public subnets"]
    hb["Heartbeat target group"]
    app["Default target group"]
    ec2["Private EC2 · Python receiver · us-east-1a"]
    ep["Interface endpoints · ssm and ssmmessages"]
    alb -->|"POST /heartbeat"| hb
    alb -->|"Other requests"| app
    hb -->|"HTTP 8080"| ec2
    app -->|"HTTP 8080"| ec2
    ec2 -->|"HTTPS 443"| ep
  end
  site -->|"HTTPS 443 · allowed source IP"| alb
  ep --> ssm["AWS Systems Manager"]
  hb -.->|"Target 2xx count"| cw["CloudWatch · missing heartbeat"]
  cw -->|"ALARM or OK"| sns["SNS email notification"]
```

The solid arrows show traffic and notification paths. The dotted arrow shows the metric CloudWatch evaluates. Both target groups probe `/health` and register the same EC2 instance.

| Availability Zone | Public subnet | Private subnet | Placement |
| --- | --- | --- | --- |
| us-east-1a | 10.42.0.0/24 | 10.42.10.0/24 | ALB in public, receiver and both endpoints in private |
| us-east-1b | 10.42.1.0/24 | 10.42.11.0/24 | ALB in public, private subnet available for expansion |

The public subnets route internet traffic through an internet gateway. The instance has no public IP or NAT gateway. Its security group accepts TCP 8080 from the ALB security group. Systems Manager uses the instance role and private endpoints over TCP 443, so administration requires no inbound SSH rule.

## How the heartbeat works

1. [PowerShell](app/sender.ps1) generates a message ID and sends JSON containing `site` and `message_id`. It waits 60 seconds after each attempt.
2. curl connects to the ALB DNS name while verifying `heartbeat.test` against the lab certificate. TLS terminates at the ALB.
3. The HTTPS listener matches both the method and path. The dedicated target group keeps successful requests to other routes out of the heartbeat count.
4. The [Python receiver](app/receiver.py) validates the message, writes a JSON event to the systemd journal and returns HTTP 204. The sender reports success only when curl exits successfully and receives 204.

[CloudWatch](monitoring.tf) evaluates the sum of `HTTPCode_Target_2XX_Count` for the ALB and heartbeat target group. The alarm requires three breaching 60-second periods out of three. A sum below one or a missing period counts as a breach. One qualifying period can clear the alarm.

**Scope:** The alarm counts any target 2xx response on this route. It cannot distinguish sites, authenticate the sender or identify the cause of an outage. A second sender could mask a failure. A production design would authenticate senders, track each site independently and add a receiver in the second zone.

## Test evidence

### Follow one message

On December 20, 2026, the sender reported success at 12:39:29 EST. The receiver recorded the same ID at 17:39:30 UTC and logged HTTP 204. The shared ID connects the two records across time zones.

```text
e8ced1c7-e76e-4799-a260-3b535199d610
```

<details>
<summary>Trace the same message in PowerShell and the EC2 journal</summary>

![Sender success with message ID](docs/screenshots/aws-lab-09-heartbeat-sender.png)

![Receiver logs showing the matching ID and HTTP 204](docs/screenshots/aws-lab-09-ec2-receiver-logs.png)

</details>

### Interrupt and resume the sender

| December 22, 2026 · UTC | Observation |
| --- | --- |
| 19:31 | CloudWatch entered ALARM after three missing periods. SNS delivered the outage email. |
| 19:46 | The metric recorded one successful target response in this minute. |
| 19:49 | CloudWatch returned to OK and SNS delivered the recovery email. Two periods were still missing. |

The alarm stayed active for 18 minutes. That duration includes the interruption. The test establishes that alerts worked in both directions. It does not establish the receiver's health throughout the interruption.

<details>
<summary>Inspect the CloudWatch state changes</summary>

![Alarm during interruption](docs/screenshots/aws-lab-11-cloudwatch-alarm.png)

![Transition from ALARM to OK](docs/screenshots/aws-lab-11-cloudwatch-recovery.png)

</details>

<details>
<summary>View redacted SNS notifications</summary>

These email images are AI-edited for privacy. The original terminal captures above show the observed alarm states.

![Outage notification](docs/screenshots/aws-lab-11-sns-outage-redacted.png)

![Recovery notification](docs/screenshots/aws-lab-11-sns-recovery-redacted.png)

</details>

## Reproduce the lab

Use Windows PowerShell with Terraform, AWS CLI credentials for a lab account and curl.exe. Run the commands from the repository root. Check that the AMI pinned in [compute.tf](compute.tf) is still available in `us-east-1`. EC2, the ALB and interface endpoints can incur charges while deployed.

```powershell
aws sts get-caller-identity
if (!(Test-Path .\terraform.tfvars)) {
    Copy-Item .\terraform.tfvars.example .\terraform.tfvars
}
```

Edit `terraform.tfvars` with your public IPv4 address followed by `/32` and an email address you control. Keep this file, plans and Terraform state private. The state contains the lab TLS private key.

```powershell
terraform init
terraform validate
terraform plan
terraform apply
```

Review the proposed resources before approving. Confirm the SNS subscription by email. Once the target is healthy, start the sender.

```powershell
.\app\sender.ps1
```

In a second PowerShell terminal, check the alarm.

```powershell
aws cloudwatch describe-alarms --region us-east-1 --alarm-names home-lab-heartbeat-missing --query 'MetricAlarms[0].[StateValue,StateReason]' --output text
```

Use Session Manager to run these checks on EC2. Match a sender ID to a received event.

```bash
sudo systemctl is-active heartbeat
curl -i http://127.0.0.1:8080/health
sudo journalctl -u heartbeat -n 30 --no-pager
```

After the alarm reaches OK, stop the sender with Ctrl+C. Wait for the ALARM notification, restart the sender and verify the recovery email.

## Diagnose a missing heartbeat

| Observation | Next check |
| --- | --- |
| Sender fails before receiving HTTP | Check the public source IP, ALB ingress, DNS and certificate validity. |
| Receiver returns HTTP 400 | Check the JSON fields and message size against the receiver validation rules. |
| Target is unhealthy | Compare the ALB target reason with local service status, port 8080 and the local health response. |
| Heartbeats succeed but the alarm persists | Check the listener rule, target group dimensions and metric timestamps. |

### Receiver failure drill • December 23, 2026

At 14:52:18 UTC, the receiver accepted a heartbeat and returned HTTP 204. Twelve seconds later I stopped `heartbeat.service` while keeping the EC2 instance running. Session Manager remained available throughout the diagnostic checks.

| Check | Observed result |
| --- | --- |
| AWS CLI target health for the application target group | `unhealthy` on port 8080 with reason `Target.FailedHealthChecks` |
| `sudo systemctl status heartbeat` | `inactive (dead)` following a clean stop |
| `sudo ss -lntp` | No TCP listener on port 8080 |
| `curl -i http://127.0.0.1:8080/health` | curl error 7 before any HTTP response |

**Diagnosis:** The load balancer reported the symptom. The loopback request bypassed the load balancer and VPC network path, yet it also failed. The socket list and service status pinpointed the stopped receiver. Changing security groups would not restore the missing listener.

### Recovery results

I restarted the receiver with `sudo systemctl start heartbeat` in Session Manager. At 15:35:54 UTC, the local health check returned HTTP 200. A subsequent AWS CLI check confirmed that the application load balancer could reach the receiver again.

| Check | Service stopped | After restart |
| --- | --- | --- |
| systemd service | `inactive (dead)` | `active` |
| TCP 8080 | No listener | Python listening on `0.0.0.0:8080` |
| Local `GET /health` | Connection failed | HTTP 200 with `{"status":"ok"}` |
| Application target on port 8080 | `unhealthy` · `Target.FailedHealthChecks` | `healthy` |

The local check confirmed that the Python service could answer requests. The ALB check confirmed that the health probe also succeeded across the network. The AWS CLI query covered the application target group only. A fresh sender success would separately confirm delivery through the dedicated heartbeat route.

<details>
<summary>Inspect the restored listener and local HTTP response</summary>

![Python listening on TCP 8080 and health check returning HTTP 200](docs/screenshots/receiver-recovery.webp)

</details>

### Infrastructure teardown verification

On December 23, 2026, I destroyed the lab infrastructure
using Terraform and independently verified resource removal
using the AWS CLI.

| Validation | Result |
| --- | --- |
| Terraform destroy | 36 resources destroyed |
| Terraform state | Empty |
| Running or stopped EC2 instances | 0 |
| Load balancers (ELBv2) | 0 |
| VPC endpoints | 0 |

All AWS verification checks were performed in us-east-1.
The source code and deployment documentation remain available
for future deployments. A fresh deployment has not yet been tested.

## Tear down

Stop the sender. From the original lab directory, confirm the account and inspect the resources in the current Terraform state. Review the destroy plan and approve only if the listed resources belong to the lab.

```powershell
aws sts get-caller-identity
terraform state list
terraform plan -destroy
terraform destroy
terraform state list
```

Check that Terraform reports successful destruction and no managed lab resources remain in state. Verify the lab ALB, EC2 instance and interface endpoints in AWS before closing the lab.

## References

- [AWS Application Load Balancer metrics](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-cloudwatch-metrics.html)
- [AWS target health checks](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/check-target-health.html)
- [Terraform sensitive data](https://developer.hashicorp.com/terraform/language/manage-sensitive-data)
- [Terraform destroy](https://developer.hashicorp.com/terraform/cli/commands/destroy)
