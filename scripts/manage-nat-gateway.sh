#!/bin/bash

# NAT Gateway Management Script for Sample SSM Environment
# This script helps create and delete NAT Gateway stacks

# Load common configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/config.sh"

# Initialize configuration
if ! init_config; then
    exit 1
fi

# Set stack-specific variables
STACK_NAME="$NAT_STACK_NAME"
TEMPLATE_FILE="$NAT_TEMPLATE_FILE"
REGION="$AWS_REGION"

# Function to check if VPC stack exists
check_vpc_stack() {
    if ! check_stack_exists "$VPC_STACK_NAME"; then
        print_error "VPC stack '$VPC_STACK_NAME' does not exist. Please create it first using manage-vpc-stack.sh"
        return 1
    fi
    return 0
}

# Function to check if NAT stack exists
check_nat_stack_exists() {
    check_stack_exists "$STACK_NAME"
    return $?
}

# Function to create NAT Gateway stack
create_nat_stack() {
    print_header "Creating NAT Gateway Stack"
    
    if ! validate_template "$TEMPLATE_FILE"; then
        exit 1
    fi
    
    if check_nat_stack_exists; then
        print_warning "NAT Gateway stack already exists."
        return 1
    fi
    
    # Check if VPC stack exists
    if ! check_vpc_stack; then
        exit 1
    fi
    
    aws cloudformation create-stack \
        --stack-name "$STACK_NAME" \
        --template-body "file://$TEMPLATE_FILE" \
        --parameters ParameterKey=VPCStackName,ParameterValue="$VPC_STACK_NAME" \
        --region "$REGION" \
        --capabilities CAPABILITY_NAMED_IAM
    
    if [ $? -eq 0 ]; then
        print_success "NAT Gateway stack creation initiated."
        if wait_for_stack "$STACK_NAME" "create"; then
            get_stack_outputs "$STACK_NAME"
        else
            exit 1
        fi
    else
        print_error "Failed to initiate NAT Gateway stack creation."
        exit 1
    fi
}

# Function to delete NAT Gateway stack
delete_nat_stack() {
    print_header "Deleting NAT Gateway Stack"
    
    if ! check_nat_stack_exists; then
        print_warning "NAT Gateway stack does not exist."
        return 1
    fi
    
    read -p "Are you sure you want to delete the NAT Gateway stack? This will remove internet access for private subnets. (yes/no): " confirm
    if [[ $confirm != "yes" ]]; then
        print_status "NAT Gateway stack deletion cancelled."
        exit 0
    fi
    
    aws cloudformation delete-stack \
        --stack-name "$STACK_NAME" \
        --region "$REGION"
    
    if [ $? -eq 0 ]; then
        print_success "NAT Gateway stack deletion initiated."
        if wait_for_stack "$STACK_NAME" "delete"; then
            print_success "NAT Gateway stack deleted successfully!"
        else
            exit 1
        fi
    else
        print_error "Failed to delete NAT Gateway stack."
        exit 1
    fi
}

# Function to show stack status
show_status() {
    if check_nat_stack_exists; then
        show_stack_status "$STACK_NAME"
    else
        print_warning "NAT Gateway stack does not exist."
    fi
}

# Function to show cost estimate
show_cost_estimate() {
    print_status "NAT Gateway Cost Estimate (approximate):"
    echo "  - NAT Gateway: ~$0.045 per hour (~$32.40/month)"
    echo "  - Data processing: $0.045 per GB processed"
    echo "  - Elastic IP: Free while attached to NAT Gateway"
    echo ""
    print_warning "Costs may vary by region. Check AWS pricing for exact costs."
}

# Function to show usage
show_usage() {
    echo "Usage: $0 {create|delete|status|cost}"
    echo ""
    echo "Commands:"
    echo "  create  - Create NAT Gateway stack"
    echo "  delete  - Delete NAT Gateway stack" 
    echo "  status  - Show current stack status"
    echo "  cost    - Show cost estimate"
    echo ""
    echo "Configuration:"
    echo "  VPC Stack Name: $VPC_STACK_NAME"
    echo "  NAT Stack Name: $STACK_NAME"
    echo "  Template File: $TEMPLATE_FILE"
    echo "  Region: $REGION"
}

# Main script logic
main() {
    # Show configuration at start
    show_config_summary
    
    case "${1:-}" in
        create)
            create_nat_stack
            ;;
        delete)
            delete_nat_stack
            ;;
        status)
            show_status
            ;;
        cost)
            show_cost_estimate
            ;;
        *)
            show_usage
            exit 1
            ;;
    esac
}

# Run main function with all arguments
main "$@"