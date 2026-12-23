# AWS Site Monitoring Lab

When a remote site stops reporting, how can you tell where the connection failed?

The goal of this lab is to send a fictional site heartbeat over HTTPS to an AWS
Application Load Balancer and verify that a Linux service on a private EC2
instance received it. Terraform will define the infrastructure.

## Success criteria

- Trace a heartbeat from the client to the receiving service.
- Diagnose a failed health check and document the evidence that identifies the cause.
- Rebuild the environment from this repository and tear it down after testing.
