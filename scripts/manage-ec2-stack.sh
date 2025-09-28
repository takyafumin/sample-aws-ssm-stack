#!/bin/bash

# EC2 Stack Management Script
# This script manages the EC2 stack for the AWS SSM environment
# Usage: ./manage-ec2-stack.sh [create|update|delete|status|connect]

set -e  # Exit on any error

# ========================================
# CONFIGURATION
# ========================================

# Get the directory of the script
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source the common configuration
if [ -f "$SCRIPT_DIR/config.sh" ]; then
    source "$SCRIPT_DIR/config.sh"
else
    echo "Error: config.sh not found. Make sure you're running this script from the scripts directory."
    exit 1
fi

# ========================================
# SCRIPT SPECIFIC CONFIGURATION
# ========================================

# Check if EC2_STACK_NAME is defined in config.sh, if not set default
if [ -z "$EC2_STACK_NAME" ]; then
    EC2_STACK_NAME="${ENVIRONMENT_NAME}-ec2"
fi

# Check if EC2_TEMPLATE_FILE is defined in config.sh, if not set default
if [ -z "$EC2_TEMPLATE_FILE" ]; then
    EC2_TEMPLATE_FILE="../templates/ec2-ssm-template.yaml"
fi

# ========================================
# FUNCTIONS
# ========================================

# Function to check if AWS CLI is configured
check_aws_cli() {
    if ! aws sts get-caller-identity >/dev/null 2>&1; then
        print_error "AWS CLI is not configured or credentials are invalid."
        print_error "Please run 'aws configure' to set up your AWS credentials."
        exit 1
    fi
}

# Function to check if VPC stack exists
check_vpc_stack() {
    local vpc_stack_status
    vpc_stack_status=$(aws cloudformation describe-stacks \
        --stack-name "$VPC_STACK_NAME" \
        --region "$AWS_REGION" \
        --query 'Stacks[0].StackStatus' \
        --output text 2>/dev/null || echo "NOT_FOUND")
    
    if [ "$vpc_stack_status" = "NOT_FOUND" ]; then
        print_error "VPC stack '$VPC_STACK_NAME' does not exist."
        print_error "Please create the VPC stack first using ./manage-vpc-stack.sh create"
        exit 1
    fi
    
    if [[ "$vpc_stack_status" != *"COMPLETE"* ]]; then
        print_error "VPC stack '$VPC_STACK_NAME' is not in a stable state: $vpc_stack_status"
        print_error "Please wait for the VPC stack to complete or fix any issues."
        exit 1
    fi
    
    print_status "VPC stack '$VPC_STACK_NAME' is available: $vpc_stack_status"
}

# Function to get stack status
get_stack_status() {
    local stack_name="$1"
    aws cloudformation describe-stacks \
        --stack-name "$stack_name" \
        --region "$AWS_REGION" \
        --query 'Stacks[0].StackStatus' \
        --output text 2>/dev/null || echo "NOT_FOUND"
}

# Function to wait for stack operation to complete
wait_for_stack() {
    local stack_name="$1"
    local operation="$2"
    
    print_status "Waiting for $operation to complete for stack '$stack_name'..."
    
    # Show progress while waiting
    local spin_chars="/-\\|"
    local i=0
    while true; do
        local status=$(get_stack_status "$stack_name")
        
        if [[ "$status" == *"COMPLETE"* ]]; then
            echo ""  # New line after spinner
            print_success "$operation completed successfully!"
            break
        elif [[ "$status" == *"FAILED"* ]] || [[ "$status" == *"ROLLBACK"* ]]; then
            echo ""  # New line after spinner
            print_error "$operation failed with status: $status"
            print_error "Check the CloudFormation console for details."
            exit 1
        elif [ "$status" = "NOT_FOUND" ] && [ "$operation" = "deletion" ]; then
            echo ""  # New line after spinner
            print_success "Stack deleted successfully!"
            break
        else
            # Show spinner
            printf "\\r[%s] Status: %s" "${spin_chars:$((i%4)):1}" "$status"
            sleep 2
            ((i++))
        fi
    done
}

# Function to create EC2 stack
create_stack() {
    print_header "Creating EC2 Stack"
    
    # Check if stack already exists
    local stack_status=$(get_stack_status "$EC2_STACK_NAME")
    if [ "$stack_status" != "NOT_FOUND" ]; then
        print_error "Stack '$EC2_STACK_NAME' already exists with status: $stack_status"
        print_status "Use 'update' command to modify existing stack or 'delete' to remove it first."
        return 1
    fi
    
    # Check prerequisites
    check_aws_cli
    check_vpc_stack
    
    # Check if template file exists
    if [ ! -f "$EC2_TEMPLATE_FILE" ]; then
        print_error "Template file not found: $EC2_TEMPLATE_FILE"
        exit 1
    fi
    
    print_status "Creating EC2 stack '$EC2_STACK_NAME'..."
    print_status "Template: $EC2_TEMPLATE_FILE"
    print_status "Region: $AWS_REGION"
    
    # Create the stack
    aws cloudformation create-stack \
        --stack-name "$EC2_STACK_NAME" \
        --template-body "file://$EC2_TEMPLATE_FILE" \
        --parameters \
            "ParameterKey=EnvironmentName,ParameterValue=$ENVIRONMENT_NAME" \
            "ParameterKey=VPCStackName,ParameterValue=$VPC_STACK_NAME" \
        --capabilities CAPABILITY_NAMED_IAM \
        --region "$AWS_REGION" \
        --tags \
            "Key=Environment,Value=$ENVIRONMENT_NAME" \
            "Key=ManagedBy,Value=CloudFormation" \
            "Key=Purpose,Value=EC2-SSM-Environment" > /dev/null
    
    # Wait for completion
    wait_for_stack "$EC2_STACK_NAME" "creation"
    
    # Show stack outputs
    show_stack_outputs
}

# Function to update EC2 stack
update_stack() {
    print_header "Updating EC2 Stack"
    
    # Check if stack exists
    local stack_status=$(get_stack_status "$EC2_STACK_NAME")
    if [ "$stack_status" = "NOT_FOUND" ]; then
        print_error "EC2 stack '$EC2_STACK_NAME' does not exist."
        print_error "Use 'create' command to create the stack first."
        exit 1
    fi
    
    # Check prerequisites
    check_aws_cli
    check_vpc_stack
    
    # Check if template file exists
    if [ ! -f "$EC2_TEMPLATE_FILE" ]; then
        print_error "Template file not found: $EC2_TEMPLATE_FILE"
        exit 1
    fi
    
    print_status "Updating EC2 stack '$EC2_STACK_NAME'..."
    print_status "Current status: $stack_status"
    
    # Update the stack
    local update_output
    update_output=$(aws cloudformation update-stack \
        --stack-name "$EC2_STACK_NAME" \
        --template-body "file://$EC2_TEMPLATE_FILE" \
        --parameters \
            "ParameterKey=EnvironmentName,ParameterValue=$ENVIRONMENT_NAME" \
            "ParameterKey=VPCStackName,ParameterValue=$VPC_STACK_NAME" \
        --capabilities CAPABILITY_NAMED_IAM \
        --region "$AWS_REGION" 2>&1) || {
        
        if echo "$update_output" | grep -q "No updates are to be performed"; then
            print_status "No changes detected. Stack is already up to date."
            return 0
        else
            print_error "Failed to update stack:"
            echo "$update_output"
            exit 1
        fi
    }
    
    # Wait for completion
    wait_for_stack "$EC2_STACK_NAME" "update"
    
    # Show stack outputs
    show_stack_outputs
}

# Function to delete EC2 stack
delete_stack() {
    print_header "Deleting EC2 Stack"
    
    # Check if stack exists
    local stack_status=$(get_stack_status "$EC2_STACK_NAME")
    if [ "$stack_status" = "NOT_FOUND" ]; then
        print_warning "EC2 stack '$EC2_STACK_NAME' does not exist. Nothing to delete."
        return 0
    fi
    
    check_aws_cli
    
    # Confirm deletion
    print_warning "This will delete all EC2 instances and associated resources in the stack '$EC2_STACK_NAME'."
    read -p "Are you sure you want to continue? (y/N): " -n 1 -r
    echo  # New line
    
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_status "Deletion cancelled."
        exit 0
    fi
    
    print_status "Deleting EC2 stack '$EC2_STACK_NAME'..."
    
    # Delete the stack
    aws cloudformation delete-stack \
        --stack-name "$EC2_STACK_NAME" \
        --region "$AWS_REGION"
    
    # Wait for completion
    wait_for_stack "$EC2_STACK_NAME" "deletion"
}

# Function to show stack status
show_status() {
    print_header "EC2 Stack Status"
    
    local stack_status=$(get_stack_status "$EC2_STACK_NAME")
    
    if [ "$stack_status" = "NOT_FOUND" ]; then
        print_warning "EC2 stack '$EC2_STACK_NAME' does not exist."
        print_status ""
        print_status "To create the stack, run:"
        print_status "  $0 create"
        return 1
    fi
    
    print_status "Stack Name: $EC2_STACK_NAME"
    print_status "Status: $stack_status"
    print_status "Region: $AWS_REGION"
    
    # Show additional details if stack exists
    local stack_info
    stack_info=$(aws cloudformation describe-stacks \
        --stack-name "$EC2_STACK_NAME" \
        --region "$AWS_REGION" \
        --query 'Stacks[0].[CreationTime,LastUpdatedTime]' \
        --output table 2>/dev/null)
    
    if [ $? -eq 0 ]; then
        echo ""
        print_status "Stack Details:"
        echo "$stack_info"
    fi
    
    # Show stack outputs if available
    show_stack_outputs
    
    # Show EC2 instances
    show_ec2_instances
}

# Function to show stack outputs
show_stack_outputs() {
    local outputs
    outputs=$(aws cloudformation describe-stacks \
        --stack-name "$EC2_STACK_NAME" \
        --region "$AWS_REGION" \
        --query 'Stacks[0].Outputs[?OutputKey!=`SSMConnectionCommand1` && OutputKey!=`SSMConnectionCommand2`].[OutputKey,OutputValue,Description]' \
        --output table 2>/dev/null)
    
    if [ $? -eq 0 ] && [ -n "$outputs" ]; then
        echo ""
        print_status "Stack Outputs:"
        echo "$outputs"
        
        # Show SSM connection commands separately
        local connection_commands
        connection_commands=$(aws cloudformation describe-stacks \
            --stack-name "$EC2_STACK_NAME" \
            --region "$AWS_REGION" \
            --query 'Stacks[0].Outputs[?starts_with(OutputKey, `SSMConnectionCommand`)].[OutputKey,OutputValue]' \
            --output text 2>/dev/null)
        
        if [ -n "$connection_commands" ]; then
            echo ""
            print_status "SSM Connection Commands:"
            echo "$connection_commands" | while read -r key value; do
                echo "  $key: $value"
            done
        fi
    fi
}

# Function to show EC2 instances
show_ec2_instances() {
    echo ""
    print_status "EC2 Instances in this stack:"
    
    # Get instances by stack name tag
    local instances
    instances=$(aws ec2 describe-instances \
        --region "$AWS_REGION" \
        --filters \
            "Name=tag:aws:cloudformation:stack-name,Values=$EC2_STACK_NAME" \
            "Name=instance-state-name,Values=running,pending,stopping,stopped" \
        --query 'Reservations[*].Instances[*].[InstanceId,State.Name,InstanceType,Tags[?Key==`Name`].Value|[0]]' \
        --output table 2>/dev/null)
    
    if [ $? -eq 0 ] && [ -n "$instances" ]; then
        echo "$instances"
    else
        print_status "No EC2 instances found for this stack."
    fi
}

# Function to connect to EC2 instance via SSM
connect_to_instance() {
    print_header "Connect to EC2 Instance via SSM"
    
    # Check if stack exists
    local stack_status=$(get_stack_status "$EC2_STACK_NAME")
    if [ "$stack_status" = "NOT_FOUND" ]; then
        print_error "EC2 stack '$EC2_STACK_NAME' does not exist."
        exit 1
    fi
    
    check_aws_cli
    
    # Get available instances
    local instances
    instances=$(aws ec2 describe-instances \
        --region "$AWS_REGION" \
        --filters \
            "Name=tag:aws:cloudformation:stack-name,Values=$EC2_STACK_NAME" \
            "Name=instance-state-name,Values=running" \
        --query 'Reservations[*].Instances[*].[InstanceId,Tags[?Key==`Name`].Value|[0]]' \
        --output text 2>/dev/null)
    
    if [ -z "$instances" ]; then
        print_error "No running EC2 instances found for this stack."
        exit 1
    fi
    
    print_status "Available instances:"
    echo "$instances" | nl
    
    # Let user choose instance if multiple exist
    local instance_count
    instance_count=$(echo "$instances" | wc -l | tr -d ' ')
    
    local selected_instance
    if [ "$instance_count" -eq 1 ]; then
        selected_instance=$(echo "$instances" | awk '{print $1}')
    else
        echo ""
        read -p "Select instance number (1-$instance_count): " choice
        selected_instance=$(echo "$instances" | sed -n "${choice}p" | awk '{print $1}')
        
        if [ -z "$selected_instance" ]; then
            print_error "Invalid selection."
            exit 1
        fi
    fi
    
    print_status "Connecting to instance: $selected_instance"
    print_status "Starting SSM session..."
    
    # Start SSM session
    aws ssm start-session \
        --target "$selected_instance" \
        --region "$AWS_REGION"
}

# Function to show usage
show_usage() {
    echo "Usage: $0 {create|update|delete|status|connect}"
    echo ""
    echo "Commands:"
    echo "  create    - Create the EC2 stack"
    echo "  update    - Update the existing EC2 stack"
    echo "  delete    - Delete the EC2 stack"
    echo "  status    - Show stack status and information"
    echo "  connect   - Connect to EC2 instance via SSM Session Manager"
    echo ""
    echo "Examples:"
    echo "  $0 create     # Create EC2 instances"
    echo "  $0 status     # Check current status"
    echo "  $0 connect    # Connect to an instance via SSM"
    echo "  $0 delete     # Remove all EC2 resources"
    echo ""
    echo "Prerequisites:"
    echo "  - VPC stack must exist (use ./manage-vpc-stack.sh create first)"
    echo "  - AWS CLI configured with appropriate permissions"
    echo "  - Session Manager plugin installed for 'connect' command"
}

# ========================================
# MAIN SCRIPT LOGIC
# ========================================

# Check if command is provided
if [ $# -eq 0 ]; then
    print_error "No command specified."
    show_usage
    exit 1
fi

# Process command
case "$1" in
    create)
        create_stack
        ;;
    update)
        update_stack
        ;;
    delete)
        delete_stack
        ;;
    status)
        show_status
        ;;
    connect)
        connect_to_instance
        ;;
    help|--help|-h)
        show_usage
        ;;
    *)
        print_error "Unknown command: $1"
        show_usage
        exit 1
        ;;
esac