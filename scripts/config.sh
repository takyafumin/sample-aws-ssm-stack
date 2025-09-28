#!/bin/bash

# Common Configuration for AWS CloudFormation Stack Management
# This file contains shared configuration values used across all stack management scripts

# ========================================
# STACK CONFIGURATION
# ========================================

# Base name for the environment (used as prefix for all stacks)
ENVIRONMENT_NAME="sample-ssm"

# Individual stack names
VPC_STACK_NAME="${ENVIRONMENT_NAME}-vpc"
NAT_STACK_NAME="${ENVIRONMENT_NAME}-nat"
EC2_STACK_NAME="${ENVIRONMENT_NAME}-ec2"

# ========================================
# AWS CONFIGURATION
# ========================================

# AWS Region
AWS_REGION="ap-northeast-1"

# ========================================
# TEMPLATE PATHS
# ========================================

# CloudFormation template paths (relative to scripts directory)
VPC_TEMPLATE_FILE="../templates/vpc-ssm-template.yaml"
NAT_TEMPLATE_FILE="../templates/nat-gateway-template.yaml"
EC2_TEMPLATE_FILE="../templates/ec2-ssm-template.yaml"

# ========================================
# COLORS FOR OUTPUT
# ========================================

# Color definitions for consistent output formatting
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
PURPLE='\033[0;35m'
NC='\033[0m' # No Color

# ========================================
# COMMON FUNCTIONS
# ========================================

# Function to print colored output
print_status() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

print_debug() {
    echo -e "${CYAN}[DEBUG]${NC} $1"
}

print_header() {
    echo -e "${PURPLE}========================================${NC}"
    echo -e "${PURPLE} $1${NC}"
    echo -e "${PURPLE}========================================${NC}"
}

# Function to check if AWS CLI is installed and configured
check_aws_cli() {
    if ! command -v aws &> /dev/null; then
        print_error "AWS CLI is not installed. Please install it first."
        return 1
    fi
    
    if ! aws sts get-caller-identity &> /dev/null; then
        print_error "AWS CLI is not configured. Please run 'aws configure' first."
        return 1
    fi
    
    print_success "AWS CLI is properly configured"
    return 0
}

# Function to check if jq is installed (for JSON parsing)
check_jq() {
    if ! command -v jq &> /dev/null; then
        print_warning "jq is not installed. Some features may be limited."
        print_status "Install jq with: brew install jq (macOS) or sudo apt-get install jq (Linux)"
        return 1
    fi
    return 0
}

# Function to check if stack exists
check_stack_exists() {
    local stack_name=$1
    aws cloudformation describe-stacks --stack-name "$stack_name" --region "$AWS_REGION" &> /dev/null
    return $?
}

# Function to wait for stack operation to complete
wait_for_stack() {
    local stack_name=$1
    local operation=$2
    
    print_status "Waiting for stack '$stack_name' $operation to complete..."
    
    aws cloudformation wait "stack-${operation}-complete" --stack-name "$stack_name" --region "$AWS_REGION"
    local wait_result=$?
    
    if [ $wait_result -eq 0 ]; then
        print_success "Stack '$stack_name' $operation completed successfully!"
        return 0
    else
        print_error "Stack '$stack_name' $operation failed or timed out."
        
        # Show stack events for debugging
        print_status "Recent stack events for debugging:"
        aws cloudformation describe-stack-events \
            --stack-name "$stack_name" \
            --region "$AWS_REGION" \
            --query 'StackEvents[0:5].[Timestamp,ResourceStatus,ResourceType,LogicalResourceId,ResourceStatusReason]' \
            --output table 2>/dev/null || print_warning "Could not retrieve stack events"
        
        return 1
    fi
}

# Function to get and display stack outputs
get_stack_outputs() {
    local stack_name=$1
    
    if ! check_stack_exists "$stack_name"; then
        print_warning "Stack '$stack_name' does not exist."
        return 1
    fi
    
    print_status "Stack outputs for '$stack_name':"
    aws cloudformation describe-stacks \
        --stack-name "$stack_name" \
        --region "$AWS_REGION" \
        --query 'Stacks[0].Outputs[*].[OutputKey,OutputValue,Description]' \
        --output table 2>/dev/null || print_warning "Could not retrieve stack outputs"
}

# Function to display stack status
show_stack_status() {
    local stack_name=$1
    
    if check_stack_exists "$stack_name"; then
        print_status "Stack '$stack_name' status:"
        aws cloudformation describe-stacks \
            --stack-name "$stack_name" \
            --region "$AWS_REGION" \
            --query 'Stacks[0].[StackName,StackStatus,CreationTime,LastUpdatedTime]' \
            --output table 2>/dev/null || print_warning "Could not retrieve stack status"
        echo
        get_stack_outputs "$stack_name"
    else
        print_warning "Stack '$stack_name' does not exist."
    fi
}

# Function to display stack events
show_stack_events() {
    local stack_name=$1
    local event_count=${2:-10}
    
    if check_stack_exists "$stack_name"; then
        print_status "Recent events for stack '$stack_name':"
        aws cloudformation describe-stack-events \
            --stack-name "$stack_name" \
            --region "$AWS_REGION" \
            --query "StackEvents[0:${event_count}].[Timestamp,ResourceStatus,ResourceType,LogicalResourceId,ResourceStatusReason]" \
            --output table 2>/dev/null || print_warning "Could not retrieve stack events"
    else
        print_warning "Stack '$stack_name' does not exist."
    fi
}

# Function to validate template file
validate_template() {
    local template_file=$1
    
    if [ ! -f "$template_file" ]; then
        print_error "Template file not found: $template_file"
        return 1
    fi
    
    print_status "Validating template: $template_file"
    aws cloudformation validate-template \
        --template-body "file://$template_file" \
        --region "$AWS_REGION" > /dev/null 2>&1
    
    if [ $? -eq 0 ]; then
        print_success "Template validation passed"
        return 0
    else
        print_error "Template validation failed"
        return 1
    fi
}

# Function to show configuration summary
show_config_summary() {
    print_header "Current Configuration"
    echo "Environment Name: $ENVIRONMENT_NAME"
    echo "VPC Stack Name: $VPC_STACK_NAME"
    echo "NAT Stack Name: $NAT_STACK_NAME"
    echo "AWS Region: $AWS_REGION"
    echo "VPC Template: $VPC_TEMPLATE_FILE"
    echo "NAT Template: $NAT_TEMPLATE_FILE"
    echo
}

# Initialization function
init_config() {
    # Check if we're in the correct directory
    if [ ! -d "../templates" ]; then
        print_error "Templates directory not found. Make sure you're running this script from the scripts directory."
        return 1
    fi
    
    # Check AWS CLI
    if ! check_aws_cli; then
        return 1
    fi
    
    # Check jq (optional but recommended)
    check_jq
    
    print_debug "Configuration loaded successfully"
    return 0
}