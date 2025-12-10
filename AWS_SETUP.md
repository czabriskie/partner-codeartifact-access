# AWS Setup Guide: CodeArtifact Cross-Account Access

This guide explains how to set up AWS IAM roles and policies to grant cross-account access to a CodeArtifact repository.

## Overview

Cross-account access involves two AWS accounts:

1. **CodeArtifact Account**: The AWS account that owns the CodeArtifact domain and repository
2. **Partner Account**: The AWS account that needs read access to the CodeArtifact repository

## Architecture

```
Partner Account (123456789012)
    └── IAM User/Group
        └── Policy: AssumeRole permission
            └── Assumes Role in CodeArtifact Account ──┐
                                                        │
                                                        ▼
CodeArtifact Account (987654321098)
    └── IAM Role (with Trust Policy)
        └── Policy: CodeArtifact read permissions
            └── Can access CodeArtifact domain/repository
```

## Setup Instructions

### Part 1: CodeArtifact Account Setup

This is performed by the administrator of the account that owns the CodeArtifact repository.

#### Step 1: Create IAM Policy for CodeArtifact Access

Create a policy named `CodeArtifactRepoReadOnly`:

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "CodeArtifactDomainAccess",
            "Effect": "Allow",
            "Action": [
                "codeartifact:GetAuthorizationToken"
            ],
            "Resource": "arn:aws:codeartifact:<REGION>:<CODEARTIFACT_ACCOUNT_ID>:domain/<DOMAIN_NAME>"
        },
        {
            "Sid": "CodeArtifactRepositoryAccess",
            "Effect": "Allow",
            "Action": [
                "codeartifact:GetRepositoryEndpoint",
                "codeartifact:ReadFromRepository",
                "codeartifact:DescribePackageVersion",
                "codeartifact:ListPackageVersions"
            ],
            "Resource": "arn:aws:codeartifact:<REGION>:<CODEARTIFACT_ACCOUNT_ID>:repository/<DOMAIN_NAME>/<REPOSITORY_NAME>"
        },
        {
            "Sid": "STSGetServiceBearerToken",
            "Effect": "Allow",
            "Action": [
                "sts:GetServiceBearerToken"
            ],
            "Resource": "*",
            "Condition": {
                "StringEquals": {
                    "sts:AWSServiceName": "codeartifact.amazonaws.com"
                }
            }
        }
    ]
}
```

**Replace these placeholders:**
- `<REGION>`: AWS region (e.g., `us-east-1`, `eu-central-1`)
- `<CODEARTIFACT_ACCOUNT_ID>`: Account ID that owns CodeArtifact
- `<DOMAIN_NAME>`: CodeArtifact domain name
- `<REPOSITORY_NAME>`: CodeArtifact repository name

**Example:**
```json
"Resource": "arn:aws:codeartifact:us-east-1:987654321098:domain/my-company"
"Resource": "arn:aws:codeartifact:us-east-1:987654321098:repository/my-company/pypi"
```

#### Step 2: Create IAM Role with Trust Policy

Create a role named `PartnerCodeArtifactReadOnlyRole`:

**Trust Policy (Trust Relationship):**

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "AWS": "arn:aws:iam::<PARTNER_ACCOUNT_ID>:root"
            },
            "Action": "sts:AssumeRole",
            "Condition": {
                "StringEquals": {
                    "sts:ExternalId": "<OPTIONAL_EXTERNAL_ID>"
                }
            }
        }
    ]
}
```

**Replace these placeholders:**
- `<PARTNER_ACCOUNT_ID>`: The AWS account ID that needs access
- `<OPTIONAL_EXTERNAL_ID>`: (Optional) External ID for additional security

**For multiple partner accounts**, add them to the Principal:

```json
"Principal": {
    "AWS": [
        "arn:aws:iam::123456789012:root",
        "arn:aws:iam::111111111111:root",
        "arn:aws:iam::222222222222:root"
    ]
}
```

**Note:** Remove the `Condition` block if you're not using an External ID.

#### Step 3: Attach Policy to Role

Attach the `CodeArtifactRepoReadOnly` policy created in Step 1 to the `PartnerCodeArtifactReadOnlyRole` role.

**Via AWS Console:**
1. Go to IAM → Roles → `PartnerCodeArtifactReadOnlyRole`
2. Attach policies → Select `CodeArtifactRepoReadOnly`

**Via AWS CLI:**
```bash
aws iam attach-role-policy \
  --role-name PartnerCodeArtifactReadOnlyRole \
  --policy-arn arn:aws:iam::<CODEARTIFACT_ACCOUNT_ID>:policy/CodeArtifactRepoReadOnly
```

---

### Part 2: Partner Account Setup

This is performed by the administrator of the account that needs access to CodeArtifact.

#### Step 1: Create IAM Policy for Assuming the Role

Create a policy named `AssumePartnerCodeArtifactReadOnlyRole`:

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "AssumeCodeArtifactRole",
            "Effect": "Allow",
            "Action": "sts:AssumeRole",
            "Resource": "arn:aws:iam::<CODEARTIFACT_ACCOUNT_ID>:role/PartnerCodeArtifactReadOnlyRole"
        }
    ]
}
```

**Replace:**
- `<CODEARTIFACT_ACCOUNT_ID>`: Account ID that owns CodeArtifact

**Example:**
```json
"Resource": "arn:aws:iam::987654321098:role/PartnerCodeArtifactReadOnlyRole"
```

#### Step 2: Attach Policy to IAM Users or Groups

Attach the `AssumePartnerCodeArtifactReadOnlyRole` policy to:
- Individual IAM users who need access, OR
- An IAM group (e.g., `PartnerDevelopers`) that contains those users

**Via AWS Console:**
1. Go to IAM → Groups → Create group (e.g., `PartnerDevelopers`)
2. Attach policies → Select `AssumePartnerCodeArtifactReadOnlyRole`
3. Add users to the group

**Via AWS CLI:**
```bash
# Create group
aws iam create-group --group-name PartnerDevelopers

# Attach policy to group
aws iam attach-group-policy \
  --group-name PartnerDevelopers \
  --policy-arn arn:aws:iam::<PARTNER_ACCOUNT_ID>:policy/AssumePartnerCodeArtifactReadOnlyRole

# Add user to group
aws iam add-user-to-group \
  --group-name PartnerDevelopers \
  --user-name developer-username
```

#### Step 3: Configure AWS Profile

Users in the Partner Account should configure their `~/.aws/config`:

```ini
[profile codeartifact-access]
role_arn = arn:aws:iam::<CODEARTIFACT_ACCOUNT_ID>:role/PartnerCodeArtifactReadOnlyRole
source_profile = default
region = <REGION>
```

**Replace:**
- `<CODEARTIFACT_ACCOUNT_ID>`: Account ID that owns CodeArtifact
- `<REGION>`: AWS region (e.g., `us-east-1`)

**Example:**
```ini
[profile codeartifact-access]
role_arn = arn:aws:iam::987654321098:role/PartnerCodeArtifactReadOnlyRole
source_profile = default
region = us-east-1
```

---

## Same-Account Setup (No Cross-Account Access)

If users are in the **same account** as CodeArtifact, you don't need role assumption:

### Option 1: Direct Policy Attachment

Attach the `CodeArtifactRepoReadOnly` policy directly to IAM users or groups.

### Option 2: Use IAM Role (Still Recommended)

Even in the same account, using a role provides better security:

**Trust Policy (same account):**
```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "AWS": "arn:aws:iam::<SAME_ACCOUNT_ID>:root"
            },
            "Action": "sts:AssumeRole"
        }
    ]
}
```

Users can then assume the role without cross-account complexity.

---

## Verification

### Test Role Assumption (Partner Account)

```bash
aws sts assume-role \
  --role-arn arn:aws:iam::<CODEARTIFACT_ACCOUNT_ID>:role/PartnerCodeArtifactReadOnlyRole \
  --role-session-name test-session \
  --profile default
```

If successful, you'll get temporary credentials.

### Test CodeArtifact Access

```bash
# Using the configured profile
aws codeartifact get-authorization-token \
  --domain <DOMAIN_NAME> \
  --domain-owner <CODEARTIFACT_ACCOUNT_ID> \
  --region <REGION> \
  --profile codeartifact-access \
  --query authorizationToken \
  --output text
```

---

## Security Considerations

### Domain-Level Access

**Important:** Once a user has `GetAuthorizationToken` permission for a domain and `ReadFromRepository` for any repository in that domain, they can access **all packages in all repositories within that domain**.

CodeArtifact authorization tokens are domain-scoped, not repository-scoped. Repository-level and package-level IAM policies control API access but do not restrict package downloads with pip/uv.

**To enforce strict isolation:**
- Use **separate domains** for different access levels
- Do not rely on repository-level or package-level restrictions for pip/uv downloads

### External IDs

For enhanced security in cross-account scenarios, use External IDs:

1. Generate a unique External ID (e.g., UUID)
2. Share it securely with the partner account
3. Add to the trust policy in the CodeArtifact account
4. Partner must specify it when assuming the role

### Least Privilege

- Grant only `ReadFromRepository` permissions (no write/publish)
- Limit to specific domains and repositories
- Use separate roles for different partner organizations
- Regularly audit who has access

---

## Troubleshooting

### "User is not authorized to perform: sts:AssumeRole"

**Cause:** Partner account user doesn't have permission to assume the role.

**Solution:** Verify the `AssumePartnerCodeArtifactReadOnlyRole` policy is attached to the user or their group.

### "Access Denied" when calling CodeArtifact APIs

**Cause:** The role in the CodeArtifact account doesn't have the necessary permissions.

**Solution:** Verify the `CodeArtifactRepoReadOnly` policy is attached to the role and has correct resource ARNs.

### "Trust relationship invalid"

**Cause:** The trust policy on the role doesn't allow the partner account to assume it.

**Solution:** Verify the trust policy on `PartnerCodeArtifactReadOnlyRole` includes the partner account ID.

### Region or Domain Name Mismatch

**Cause:** ARNs in policies don't match actual CodeArtifact resources.

**Solution:** Double-check:
- Region matches in ARNs and AWS CLI commands
- Domain name is correct
- Repository name is correct
- Account IDs are accurate

---

## Summary Checklist

### CodeArtifact Account
- [ ] Create `CodeArtifactRepoReadOnly` policy with correct ARNs
- [ ] Create `PartnerCodeArtifactReadOnlyRole` role
- [ ] Configure trust policy to allow partner account
- [ ] Attach policy to role
- [ ] Share role ARN with partner account

### Partner Account
- [ ] Create `AssumePartnerCodeArtifactReadOnlyRole` policy
- [ ] Create `PartnerDevelopers` group (or attach to users directly)
- [ ] Attach policy to group/users
- [ ] Configure AWS profile with role ARN
- [ ] Test access

---

## Example: Complete Setup

**CodeArtifact Account: 987654321098**
- Domain: `my-company`
- Repository: `pypi`
- Region: `us-east-1`

**Partner Account: 123456789012**

### CodeArtifact Account Policy ARNs:
```
arn:aws:codeartifact:us-east-1:987654321098:domain/my-company
arn:aws:codeartifact:us-east-1:987654321098:repository/my-company/pypi
```

### Role ARN to Share:
```
arn:aws:iam::987654321098:role/PartnerCodeArtifactReadOnlyRole
```

### Partner Account Policy:
```json
{
    "Resource": "arn:aws:iam::987654321098:role/PartnerCodeArtifactReadOnlyRole"
}
```

### Partner AWS Config:
```ini
[profile codeartifact-access]
role_arn = arn:aws:iam::987654321098:role/PartnerCodeArtifactReadOnlyRole
source_profile = default
region = us-east-1
```
