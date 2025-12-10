# CodeArtifact Cross-Account Access

This guide explains how to use the `set-codeartifact-tokens.sh` script to configure UV and PIP to pull packages from the Zontal CodeArtifact repository when accessing from a different AWS account.

## Prerequisites

- AWS CLI installed ([Installation Guide](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html))
- AWS credentials configured with cross-account role access
- `jq` installed for JSON parsing (`brew install jq` on macOS)
- Python package manager: `pip` and/or `uv`

## Quick Start

### 1. Configure AWS Profile for Cross-Account Access

Add to `~/.aws/config`:

```ini
[profile codeartifact-access]
role_arn = arn:aws:iam::123456789012:role/CodeArtifactReadRole
source_profile = default
region = us-east-1
```

Replace the `role_arn` and `region` with values from your `example.env` file.

### 2. Set Up Environment Variables

Copy `example.env` to your home directory as `~/.config/codeartifact.env`:

```bash
mkdir -p ~/.config
cp example.env ~/.config/codeartifact.env
```

Edit `~/.config/codeartifact.env` with your specific values:

```bash
CODEARTIFACT_DOMAIN=your-domain
CODEARTIFACT_DOMAIN_OWNER=123456789012
CODEARTIFACT_REPOSITORY_ZONTAL=your-repo
AWS_REGION=us-east-1
CODEARTIFACT_ROLE_ARN=arn:aws:iam::123456789012:role/YourRoleName
```

The script will automatically source this file when loaded.

> **Alternative:** You can also place it at `~/.codeartifact.env` instead of `~/.config/codeartifact.env`

### 3. Install the Script

**Option A: Permanent installation (recommended)**

Copy the script to your configuration directory and source it in your shell:

```bash
mkdir -p ~/.config
cp set-codeartifact-tokens.sh ~/.config/set-codeartifact-tokens.sh
```

Add to your shell configuration (`~/.zshrc` or `~/.bashrc`):

```bash
source ~/.config/set-codeartifact-tokens.sh
```

Reload your shell:

```bash
source ~/.zshrc  # or ~/.bashrc
```

**Option B: One-time usage (no installation)**

Source the script directly in your current terminal session:

```bash
source set-codeartifact-tokens.sh
```

The functions will be available in your current terminal session only.

## Usage

### Configure UV and PIP for CodeArtifact

The script sets the `UV_INDEX_URL` and `PIP_INDEX_URL` environment variables to point to CodeArtifact with authentication tokens embedded.

**For cross-account access with role assumption (recommended):**

```bash
configure_codeartifact codeartifact-access true
```

- First argument: AWS profile name
- Second argument: `true` enables STS role assumption for cross-account access

**What does `true` do?**

When you pass `true` as the second argument, the script uses AWS STS (Security Token Service) to **assume the IAM role** specified in `CODEARTIFACT_ROLE_ARN`. This is required when:
- You're accessing CodeArtifact from a **different AWS account** than where it's hosted
- You need to use temporary credentials instead of long-term credentials
- The role in the CodeArtifact account trusts your AWS account/identity

The `CODEARTIFACT_ROLE_ARN` variable is **only used when `true` is passed**.

**Without role assumption (direct credentials):**

```bash
configure_codeartifact codeartifact-access
```

Use this if:
- You're accessing CodeArtifact from the **same AWS account** where it's hosted
- Your AWS profile already has **direct permissions** to CodeArtifact (no role assumption needed)
- Your credentials can directly call CodeArtifact APIs

With this approach, the script uses your AWS profile's credentials directly without assuming any role. The `CODEARTIFACT_ROLE_ARN` variable is ignored.

**Default behavior (no arguments):**

```bash
configure_codeartifact
```

If you don't pass any arguments, it defaults to:
- Profile: `default`
- Role assumption: `false` (direct credentials, no role assumption)

Both methods will:
1. Fetch a CodeArtifact authorization token (valid for 12 hours)
2. Set `PIP_INDEX_URL` and `UV_INDEX_URL` with the authenticated endpoint
3. Set `PIP_EXTRA_INDEX_URL` and `UV_EXTRA_INDEX_URL` to PyPI as fallback

**Check current configuration:**

```bash
show_codeartifact_config
```

**Clear configuration:**

```bash
clear_codeartifact
```

### Installing Packages

Once configured, install packages normally with pip or uv:

**Using pip:**

```bash
pip install your-package-name
```

**Using uv:**

```bash
uv pip install your-package-name
```

Packages will be pulled from CodeArtifact first, with PyPI as a fallback if not found.

## How It Works

The script configures your Python package managers by setting these environment variables:

- `PIP_INDEX_URL` / `UV_INDEX_URL`: Primary index (CodeArtifact with embedded auth token)
- `PIP_EXTRA_INDEX_URL` / `UV_EXTRA_INDEX_URL`: Fallback index (PyPI)

The authentication token is embedded in the URL format:
```
https://aws:TOKEN@domain-123456789012.d.codeartifact.region.amazonaws.com/pypi/repository/simple
```

## Troubleshooting

**Token expired (403 errors):**
- Tokens are valid for 12 hours
- Run `configure_codeartifact` again to refresh

**Permission denied:**
```bash
# Verify your AWS credentials
aws sts get-caller-identity --profile codeartifact-access

# Test role assumption
aws sts assume-role --role-arn $CODEARTIFACT_ROLE_ARN --role-session-name test
```

**Environment variables not persisting:**
- Make sure you sourced the script: `source ~/.config/set-codeartifact-tokens.sh`
- Variables are session-specific; run `configure_codeartifact` in each new terminal

**Package not found:**
- Check if the package exists in the CodeArtifact repository
- Verify `CODEARTIFACT_REPOSITORY_ZONTAL` is set correctly
- The fallback to PyPI should work automatically

## Configuration Variables

The script automatically loads configuration from `~/.config/codeartifact.env` (or `~/.codeartifact.env`). Set these variables:

- `CODEARTIFACT_DOMAIN`: CodeArtifact domain name
- `CODEARTIFACT_DOMAIN_OWNER`: AWS account ID that owns the domain
- `CODEARTIFACT_REPOSITORY_ZONTAL`: Repository name
- `AWS_REGION`: AWS region
- `CODEARTIFACT_ROLE_ARN`: IAM role ARN for cross-account access

If not set in the `.env` file, the script falls back to default values.

## Manual Setup (Without the Script)

If you prefer to set up CodeArtifact authentication manually without using the bash script:

### Step 1: Assume the Role (if cross-account)

```bash
# Assume the role and get temporary credentials
aws sts assume-role \
  --role-arn arn:aws:iam::123456789012:role/CodeArtifactReadRole \
  --role-session-name codeartifact-session \
  --profile your-profile

# Export the temporary credentials (replace with actual values from output)
export AWS_ACCESS_KEY_ID="ASIA..."
export AWS_SECRET_ACCESS_KEY="..."
export AWS_SESSION_TOKEN="..."
```

### Step 2: Get CodeArtifact Token

```bash
# Get the authorization token
export CODEARTIFACT_AUTH_TOKEN=$(aws codeartifact get-authorization-token \
  --domain your-domain \
  --domain-owner 123456789012 \
  --region us-east-1 \
  --query authorizationToken \
  --output text)
```

### Step 3: Get Repository Endpoint

```bash
# Get the repository endpoint
export CODEARTIFACT_ENDPOINT=$(aws codeartifact get-repository-endpoint \
  --domain your-domain \
  --domain-owner 123456789012 \
  --repository your-repo \
  --format pypi \
  --region us-east-1 \
  --query repositoryEndpoint \
  --output text)
```

### Step 4: Configure PIP/UV

```bash
# Set the index URLs with embedded token
export PIP_INDEX_URL="${CODEARTIFACT_ENDPOINT}/simple"
export PIP_INDEX_URL="${PIP_INDEX_URL/https:\/\//https://aws:${CODEARTIFACT_AUTH_TOKEN}@}"
export UV_INDEX_URL="$PIP_INDEX_URL"

# Set PyPI as fallback
export PIP_EXTRA_INDEX_URL="https://pypi.org/simple"
export UV_EXTRA_INDEX_URL="https://pypi.org/simple"
```

Now you can use `pip install` or `uv pip install` as normal.

## Security Notes

- **Never commit `.env` or AWS credentials** to version control
- **Tokens expire after 12 hours** and must be regenerated
- Tokens are scoped to read-only access for the specified repository
- Use role assumption (cross-account) for better security than long-term credentials
