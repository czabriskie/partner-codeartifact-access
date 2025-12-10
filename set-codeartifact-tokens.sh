#!/bin/bash
# ============================================================================
# CodeArtifact Authentication Functions
# ============================================================================
# These functions automate fetching CodeArtifact tokens and configuring
# pip/uv with the correct index URL.

# Source .env file if it exists (checks multiple locations)
if [[ -f "$HOME/.config/codeartifact.env" ]]; then
    source "$HOME/.config/codeartifact.env"
elif [[ -f "$HOME/.codeartifact.env" ]]; then
    source "$HOME/.codeartifact.env"
fi

# Configurable environment variables (set before sourcing or in .env file)
export CODEARTIFACT_DOMAIN="${CODEARTIFACT_DOMAIN:-zontal-development}"
export CODEARTIFACT_DOMAIN_OWNER="${CODEARTIFACT_DOMAIN_OWNER:-521310437492}"
export CODEARTIFACT_REPOSITORY_ZONTAL="${CODEARTIFACT_REPOSITORY_ZONTAL:-pypi}"
export AWS_REGION="${AWS_REGION:-eu-central-1}"
export CODEARTIFACT_ROLE_ARN="${CODEARTIFACT_ROLE_ARN:-arn:aws:iam::521310437492:role/PartnerCodeArtifactZontalRepoReadOnlyRole}"

# Fetch a new CodeArtifact authorization token
get_codeartifact_token() {
    local profile="${1:-default}"
    local use_role_assumption="${2:-false}"

    if [[ "$use_role_assumption" == "true" ]]; then
        # Assume the role first using the specified profile
        local credentials
        credentials=$(aws sts assume-role \
            --role-arn "$CODEARTIFACT_ROLE_ARN" \
            --role-session-name codeartifact-session \
            --profile "$profile" 2>&1)

        if [[ $? -ne 0 ]]; then
            echo "❌ Failed to assume role: $credentials" >&2
            return 1
        fi

        # Extract credentials
        local access_key
        local secret_key
        local session_token
        access_key=$(echo "$credentials" | jq -r '.Credentials.AccessKeyId')
        secret_key=$(echo "$credentials" | jq -r '.Credentials.SecretAccessKey')
        session_token=$(echo "$credentials" | jq -r '.Credentials.SessionToken')

        # Call CodeArtifact with temporary credentials using environment variables
        # Unset AWS_PROFILE to prevent profile settings from interfering
        AWS_ACCESS_KEY_ID="$access_key" \
        AWS_SECRET_ACCESS_KEY="$secret_key" \
        AWS_SESSION_TOKEN="$session_token" \
        aws codeartifact get-authorization-token \
            --domain "$CODEARTIFACT_DOMAIN" \
            --domain-owner "$CODEARTIFACT_DOMAIN_OWNER" \
            --region "$AWS_REGION" \
            --query authorizationToken \
            --output text
    else
        aws codeartifact get-authorization-token \
            --domain "$CODEARTIFACT_DOMAIN" \
            --domain-owner "$CODEARTIFACT_DOMAIN_OWNER" \
            --region "$AWS_REGION" \
            --profile "$profile" \
            --query authorizationToken \
            --output text
    fi
}

# Get the CodeArtifact repository endpoint URL
get_codeartifact_endpoint() {
    local profile="${1:-default}"
    local use_role_assumption="${2:-false}"

    if [[ "$use_role_assumption" == "true" ]]; then
        # Assume the role first using the specified profile
        local credentials
        credentials=$(aws sts assume-role \
            --role-arn "$CODEARTIFACT_ROLE_ARN" \
            --role-session-name codeartifact-session \
            --profile "$profile" 2>&1)

        if [[ $? -ne 0 ]]; then
            return 1
        fi

        # Extract credentials
        local access_key
        local secret_key
        local session_token
        access_key=$(echo "$credentials" | jq -r '.Credentials.AccessKeyId')
        secret_key=$(echo "$credentials" | jq -r '.Credentials.SecretAccessKey')
        session_token=$(echo "$credentials" | jq -r '.Credentials.SessionToken')

        # Call CodeArtifact with temporary credentials using environment variables
        # Unset AWS_PROFILE to prevent profile settings from interfering
        AWS_ACCESS_KEY_ID="$access_key" \
        AWS_SECRET_ACCESS_KEY="$secret_key" \
        AWS_SESSION_TOKEN="$session_token" \
        aws codeartifact get-repository-endpoint \
            --domain "$CODEARTIFACT_DOMAIN" \
            --domain-owner "$CODEARTIFACT_DOMAIN_OWNER" \
            --repository "$CODEARTIFACT_REPOSITORY_ZONTAL" \
            --format pypi \
            --region "$AWS_REGION" \
            --query repositoryEndpoint \
            --output text
    else
        aws codeartifact get-repository-endpoint \
            --domain "$CODEARTIFACT_DOMAIN" \
            --domain-owner "$CODEARTIFACT_DOMAIN_OWNER" \
            --repository "$CODEARTIFACT_REPOSITORY_ZONTAL" \
            --format pypi \
            --region "$AWS_REGION" \
            --profile "$profile" \
            --query repositoryEndpoint \
            --output text
    fi
}

# Configure pip and uv with CodeArtifact credentials
configure_codeartifact() {
    local profile="${1:-default}"
    local assume_role="${2:-false}"

    if [[ "$assume_role" == "true" ]]; then
        echo "Assuming role: $CODEARTIFACT_ROLE_ARN"
    fi

    echo "Fetching CodeArtifact token for profile: $profile"
    local token
    token=$(get_codeartifact_token "$profile" "$assume_role") || {
        echo "❌ Failed to get CodeArtifact token"
        return 1
    }

    echo "Fetching CodeArtifact endpoint"
    local endpoint
    endpoint=$(get_codeartifact_endpoint "$profile" "$assume_role") || {
        echo "❌ Failed to get CodeArtifact endpoint"
        return 1
    }

    # Extract base URL without trailing slash
    endpoint="${endpoint%/}"

    # Construct index URL with embedded token
    local index_url="$endpoint/simple"
    index_url="${index_url//"https:\/\/"/https://aws:${token}@}"

    # Export environment variables
    # Set CodeArtifact as primary index, PyPI as extra/fallback
    export PIP_INDEX_URL="$index_url"
    export UV_INDEX_URL="$index_url"
    export PIP_EXTRA_INDEX_URL="https://pypi.org/simple"
    export UV_EXTRA_INDEX_URL="https://pypi.org/simple"

    echo "✅ CodeArtifact configured successfully"
    echo "   PIP_INDEX_URL: ${PIP_INDEX_URL:0:50}..."
    echo "   PIP_EXTRA_INDEX_URL: https://pypi.org/simple"
}

# Display current CodeArtifact configuration
show_codeartifact_config() {
    echo "Current CodeArtifact Configuration:"
    echo "  Domain: $CODEARTIFACT_DOMAIN"
    echo "  Domain Owner: $CODEARTIFACT_DOMAIN_OWNER"
    echo "  Repository: $CODEARTIFACT_REPOSITORY_ZONTAL"
    echo "  Region: $AWS_REGION"

    if [[ -n "$PIP_INDEX_URL" ]]; then
        echo ""
        echo "Environment Variables (configured):"
        echo "  PIP_INDEX_URL: ${PIP_INDEX_URL:0:60}..."
        echo "  UV_INDEX_URL: ${UV_INDEX_URL:0:60}..."
        echo "  PIP_EXTRA_INDEX_URL: $PIP_EXTRA_INDEX_URL"
        echo "  UV_EXTRA_INDEX_URL: $UV_EXTRA_INDEX_URL"
    else
        echo ""
        echo "⚠️  Environment variables not set. Run: configure_codeartifact"
    fi
}

# Clear CodeArtifact configuration
clear_codeartifact() {
    unset PIP_INDEX_URL
    unset UV_INDEX_URL
    unset PIP_EXTRA_INDEX_URL
    unset UV_EXTRA_INDEX_URL
    echo "✅ CodeArtifact configuration cleared"
}

# Export functions so they're available in the shell
export -f get_codeartifact_token
export -f get_codeartifact_endpoint
export -f configure_codeartifact
export -f show_codeartifact_config
export -f clear_codeartifact