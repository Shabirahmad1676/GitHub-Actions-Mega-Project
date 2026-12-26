#!/usr/bin/env bash
set -e

REGION="ap-south-1"
CLUSTER_NAME="shabir-mega-demo-eks"

# Find the VPC created by eksctl for this cluster.
VPC_ID=$(aws ec2 describe-vpcs \
  --region "$REGION" \
  --filters "Name=tag:alpha.eksctl.io/cluster-name,Values=$CLUSTER_NAME" \
  --query 'Vpcs[0].VpcId' \
  --output text)

# Find the public route table in that VPC (active default route to an Internet Gateway).
PUBLIC_ROUTE_TABLE_ID=$(aws ec2 describe-route-tables \
  --region "$REGION" \
  --filters "Name=vpc-id,Values=$VPC_ID" \
  --query "RouteTables[?Routes[?DestinationCidrBlock=='0.0.0.0/0' && GatewayId!=null && starts_with(GatewayId, 'igw-') && State=='active']].RouteTableId | [0]" \
  --output text)

echo "EKS cluster: $CLUSTER_NAME"
echo "VPC ID: $VPC_ID"
echo "Public route table ID: $PUBLIC_ROUTE_TABLE_ID"

# Create public DevOps subnets (for SonarQube)
DEVOPS_PUBLIC_SUBNET_A_ID=$(aws ec2 create-subnet \
  --region "$REGION" \
  --vpc-id "$VPC_ID" \
  --cidr-block 192.168.128.0/27 \
  --availability-zone ap-south-1a \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=shabir-mega-demo-devops-public-a},{Key=owner,Value=shabirahmad1676},{Key=project,Value=shabir-mega-demo},{Key=purpose,Value=github-actions-mega-project},{Key=managed-by,Value=manual}]' \
  --query 'Subnet.SubnetId' \
  --output text)

DEVOPS_PUBLIC_SUBNET_B_ID=$(aws ec2 create-subnet \
  --region "$REGION" \
  --vpc-id "$VPC_ID" \
  --cidr-block 192.168.128.32/27 \
  --availability-zone ap-south-1b \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=shabir-mega-demo-devops-public-b},{Key=owner,Value=shabirahmad1676},{Key=project,Value=shabir-mega-demo},{Key=purpose,Value=github-actions-mega-project},{Key=managed-by,Value=manual}]' \
  --query 'Subnet.SubnetId' \
  --output text)

# Enable auto-assign public IPv4 on DevOps subnets
aws ec2 modify-subnet-attribute --region "$REGION" --subnet-id "$DEVOPS_PUBLIC_SUBNET_A_ID" --map-public-ip-on-launch
aws ec2 modify-subnet-attribute --region "$REGION" --subnet-id "$DEVOPS_PUBLIC_SUBNET_B_ID" --map-public-ip-on-launch

# Associate both DevOps subnets with the existing public route table
aws ec2 associate-route-table --region "$REGION" --route-table-id "$PUBLIC_ROUTE_TABLE_ID" --subnet-id "$DEVOPS_PUBLIC_SUBNET_A_ID"
aws ec2 associate-route-table --region "$REGION" --route-table-id "$PUBLIC_ROUTE_TABLE_ID" --subnet-id "$DEVOPS_PUBLIC_SUBNET_B_ID"

# Create private database subnets (for RDS PostgreSQL)
DB_PRIVATE_SUBNET_A_ID=$(aws ec2 create-subnet \
  --region "$REGION" \
  --vpc-id "$VPC_ID" \
  --cidr-block 192.168.128.64/27 \
  --availability-zone ap-south-1a \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=shabir-mega-demo-db-private-a},{Key=owner,Value=shabirahmad1676},{Key=project,Value=shabir-mega-demo},{Key=purpose,Value=github-actions-mega-project},{Key=managed-by,Value=manual}]' \
  --query 'Subnet.SubnetId' \
  --output text)

DB_PRIVATE_SUBNET_B_ID=$(aws ec2 create-subnet \
  --region "$REGION" \
  --vpc-id "$VPC_ID" \
  --cidr-block 192.168.128.96/27 \
  --availability-zone ap-south-1b \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=shabir-mega-demo-db-private-b},{Key=owner,Value=shabirahmad1676},{Key=project,Value=shabir-mega-demo},{Key=purpose,Value=github-actions-mega-project},{Key=managed-by,Value=manual}]' \
  --query 'Subnet.SubnetId' \
  --output text)

# Create dedicated private route table for databases
DB_PRIVATE_ROUTE_TABLE_ID=$(aws ec2 create-route-table \
  --region "$REGION" \
  --vpc-id "$VPC_ID" \
  --tag-specifications 'ResourceType=route-table,Tags=[{Key=Name,Value=shabir-mega-demo-db-private-rt},{Key=owner,Value=shabirahmad1676},{Key=project,Value=shabir-mega-demo},{Key=purpose,Value=github-actions-mega-project},{Key=managed-by,Value=manual}]' \
  --query 'RouteTable.RouteTableId' \
  --output text)

aws ec2 associate-route-table --region "$REGION" --route-table-id "$DB_PRIVATE_ROUTE_TABLE_ID" --subnet-id "$DB_PRIVATE_SUBNET_A_ID"
aws ec2 associate-route-table --region "$REGION" --route-table-id "$DB_PRIVATE_ROUTE_TABLE_ID" --subnet-id "$DB_PRIVATE_SUBNET_B_ID"

echo "DevOps public subnet A ID: $DEVOPS_PUBLIC_SUBNET_A_ID"
echo "DevOps public subnet B ID: $DEVOPS_PUBLIC_SUBNET_B_ID"
echo "Database private subnet A ID: $DB_PRIVATE_SUBNET_A_ID"
echo "Database private subnet B ID: $DB_PRIVATE_SUBNET_B_ID"
echo "Database private route table ID: $DB_PRIVATE_ROUTE_TABLE_ID"

# Verify subnets and route tables
aws ec2 describe-subnets \
  --region "$REGION" \
  --subnet-ids "$DEVOPS_PUBLIC_SUBNET_A_ID" "$DEVOPS_PUBLIC_SUBNET_B_ID" "$DB_PRIVATE_SUBNET_A_ID" "$DB_PRIVATE_SUBNET_B_ID" \
  --query 'Subnets[].{Name:Tags[?Key==`Name`]|[0].Value,SubnetId:SubnetId,CIDR:CidrBlock,AZ:AvailabilityZone,AutoPublicIP:MapPublicIpOnLaunch}' \
  --output table

aws ec2 describe-route-tables \
  --region "$REGION" \
  --route-table-ids "$PUBLIC_ROUTE_TABLE_ID" "$DB_PRIVATE_ROUTE_TABLE_ID" \
  --query 'RouteTables[].{RouteTableId:RouteTableId,Associations:Associations[?SubnetId!=null].SubnetId,Routes:Routes[].{Destination:DestinationCidrBlock,Gateway:GatewayId,NAT:NatGatewayId,State:State}}' \
  --output json
