#!/bin/bash

# VPC Stack Management Script for Sample SSM Environment
# This script helps create, update, and delete VPC stacks

# Load common configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/config.sh"

# Initialize configuration
if ! init_config; then
    exit 1
fi

# Set stack-specific variables
STACK_NAME="$VPC_STACK_NAME"
TEMPLATE_FILE="$VPC_TEMPLATE_FILE"
REGION="$AWS_REGION"

# Function to create VPC stack
create_stack() {
    print_header "Creating VPC Stack"
    
    if ! validate_template "$TEMPLATE_FILE"; then
        exit 1
    fi
    
    if check_stack_exists "$STACK_NAME"; then
        print_warning "Stack $STACK_NAME already exists. Use 'update' command to update it."
        exit 1
    fi
    
    # Get parameters from user or use defaults
    echo "Enter parameters (press Enter to use default values):"
    
    read -p "Environment Name (default: Sample-SSM): " env_name
    env_name=${env_name:-"Sample-SSM"}
    
    read -p "VPC CIDR (default: 10.0.0.0/16): " vpc_cidr
    vpc_cidr=${vpc_cidr:-"10.0.0.0/16"}
    
    read -p "Public Subnet CIDR (default: 10.0.0.0/20): " public_cidr
    public_cidr=${public_cidr:-"10.0.0.0/20"}
    
    read -p "Private Subnet 1 CIDR (default: 10.0.128.0/20): " private1_cidr
    private1_cidr=${private1_cidr:-"10.0.128.0/20"}
    
    read -p "Private Subnet 2 CIDR (default: 10.0.144.0/20): " private2_cidr
    private2_cidr=${private2_cidr:-"10.0.144.0/20"}
    
    read -p "Key Pair Name (default: sample-ssm-key): " key_name
    key_name=${key_name:-"sample-ssm-key"}
    
    read -p "SSH Public Key (optional, press Enter to skip): " ssh_key
    
    # Create the stack
    aws cloudformation create-stack \
        --stack-name "$STACK_NAME" \
        --template-body "file://$TEMPLATE_FILE" \
        --parameters \
            ParameterKey=EnvironmentName,ParameterValue="$env_name" \
            ParameterKey=VPCCidr,ParameterValue="$vpc_cidr" \
            ParameterKey=PublicSubnetCidr,ParameterValue="$public_cidr" \
            ParameterKey=PrivateSubnet1Cidr,ParameterValue="$private1_cidr" \
            ParameterKey=PrivateSubnet2Cidr,ParameterValue="$private2_cidr" \
            ParameterKey=KeyPairName,ParameterValue="$key_name" \
            ParameterKey=SSHPublicKey,ParameterValue="$ssh_key" \
        --capabilities CAPABILITY_NAMED_IAM \
        --region "$REGION"
    
    if [ $? -eq 0 ]; then
        print_success "Stack creation initiated successfully!"
        if wait_for_stack "$STACK_NAME" "create"; then
            get_stack_outputs "$STACK_NAME"
        else
            exit 1
        fi
    else
        print_error "Failed to create stack."
        exit 1
    fi
}

# Function to update VPC stack
update_stack() {
    print_header "Updating VPC Stack"
    
    if ! validate_template "$TEMPLATE_FILE"; then
        exit 1
    fi
    
    if ! check_stack_exists "$STACK_NAME"; then
        print_error "Stack $STACK_NAME does not exist. Use 'create' command to create it."
        exit 1
    fi
    
    # Get current parameters
    current_params=$(aws cloudformation describe-stacks --stack-name "$STACK_NAME" --region "$REGION" --query 'Stacks[0].Parameters')
    
    print_status "Current stack parameters:"
    echo "$current_params" | jq -r '.[] | "\(.ParameterKey): \(.ParameterValue)"'
    echo
    
    echo "Enter new parameters (press Enter to keep current values):"
    
    # Get parameters with current values as defaults
    current_env_name=$(echo "$current_params" | jq -r '.[] | select(.ParameterKey=="EnvironmentName") | .ParameterValue')
    read -p "Environment Name (current: $current_env_name): " env_name
    env_name=${env_name:-$current_env_name}
    
    current_vpc_cidr=$(echo "$current_params" | jq -r '.[] | select(.ParameterKey=="VPCCidr") | .ParameterValue')
    read -p "VPC CIDR (current: $current_vpc_cidr): " vpc_cidr
    vpc_cidr=${vpc_cidr:-$current_vpc_cidr}
    
    current_public_cidr=$(echo "$current_params" | jq -r '.[] | select(.ParameterKey=="PublicSubnetCidr") | .ParameterValue')
    read -p "Public Subnet CIDR (current: $current_public_cidr): " public_cidr
    public_cidr=${public_cidr:-$current_public_cidr}
    
    current_private1_cidr=$(echo "$current_params" | jq -r '.[] | select(.ParameterKey=="PrivateSubnet1Cidr") | .ParameterValue')
    read -p "Private Subnet 1 CIDR (current: $current_private1_cidr): " private1_cidr
    private1_cidr=${private1_cidr:-$current_private1_cidr}
    
    current_private2_cidr=$(echo "$current_params" | jq -r '.[] | select(.ParameterKey=="PrivateSubnet2Cidr") | .ParameterValue')
    read -p "Private Subnet 2 CIDR (current: $current_private2_cidr): " private2_cidr
    private2_cidr=${private2_cidr:-$current_private2_cidr}
    
    current_key_name=$(echo "$current_params" | jq -r '.[] | select(.ParameterKey=="KeyPairName") | .ParameterValue')
    read -p "Key Pair Name (current: $current_key_name): " key_name
    key_name=${key_name:-$current_key_name}
    
    current_ssh_key=$(echo "$current_params" | jq -r '.[] | select(.ParameterKey=="SSHPublicKey") | .ParameterValue')
    read -p "SSH Public Key (current: $current_ssh_key): " ssh_key
    ssh_key=${ssh_key:-$current_ssh_key}
    
    # Update the stack
    aws cloudformation update-stack \
        --stack-name "$STACK_NAME" \
        --template-body "file://$TEMPLATE_FILE" \
        --parameters \
            ParameterKey=EnvironmentName,ParameterValue="$env_name" \
            ParameterKey=VPCCidr,ParameterValue="$vpc_cidr" \
            ParameterKey=PublicSubnetCidr,ParameterValue="$public_cidr" \
            ParameterKey=PrivateSubnet1Cidr,ParameterValue="$private1_cidr" \
            ParameterKey=PrivateSubnet2Cidr,ParameterValue="$private2_cidr" \
            ParameterKey=KeyPairName,ParameterValue="$key_name" \
            ParameterKey=SSHPublicKey,ParameterValue="$ssh_key" \
        --capabilities CAPABILITY_NAMED_IAM \
        --region "$REGION"
    
    if [ $? -eq 0 ]; then
        print_success "Stack update initiated successfully!"
        if wait_for_stack "$STACK_NAME" "update"; then
            get_stack_outputs "$STACK_NAME"
        else
            exit 1
        fi
    else
        print_error "Failed to update stack."
        exit 1
    fi
}

# Function to delete VPC stack
delete_stack() {
    print_header "Deleting VPC Stack"
    
    if ! check_stack_exists "$STACK_NAME"; then
        print_warning "Stack $STACK_NAME does not exist."
        exit 0
    fi
    
    read -p "Are you sure you want to delete the stack '$STACK_NAME'? This action cannot be undone. (yes/no): " confirm
    if [[ $confirm != "yes" ]]; then
        print_status "Stack deletion cancelled."
        exit 0
    fi
    
    aws cloudformation delete-stack --stack-name "$STACK_NAME" --region "$REGION"
    
    if [ $? -eq 0 ]; then
        print_success "Stack deletion initiated successfully!"
        if wait_for_stack "$STACK_NAME" "delete"; then
            print_success "Stack $STACK_NAME has been successfully deleted."
        else
            exit 1
        fi
    else
        print_error "Failed to delete stack."
        exit 1
    fi
}

# Function to show stack status
show_status() {
    show_stack_status "$STACK_NAME"
}

# Function to show stack events
show_events() {
    show_stack_events "$STACK_NAME"
}

# Function to show usage
show_usage() {
    echo "Usage: $0 {create|update|delete|status|events|outputs}"
    echo
    echo "Commands:"
    echo "  create   - Create a new VPC stack"
    echo "  update   - Update an existing VPC stack"
    echo "  delete   - Delete the VPC stack"
    echo "  status   - Show stack status and basic information"
    echo "  events   - Show recent stack events"
    echo "  outputs  - Show stack outputs"
    echo
    echo "Configuration:"
    echo "  Stack Name: $STACK_NAME"
    echo "  Template: $TEMPLATE_FILE"
    echo "  Region: $REGION"
}

# Main script logic
main() {
    # Show configuration at start
    show_config_summary
    
    case "${1:-}" in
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
        events)
            show_events
            ;;
        outputs)
            if check_stack_exists "$STACK_NAME"; then
                get_stack_outputs "$STACK_NAME"
            else
                print_warning "Stack $STACK_NAME does not exist."
            fi
            ;;
        *)
            show_usage
            exit 1
            ;;
    esac
}

# Run main function with all arguments
main "$@"