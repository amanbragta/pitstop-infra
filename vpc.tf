resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "receipt-vpc"
  }
}

resource "aws_subnet" "public_az1" {
  vpc_id               = aws_vpc.main.id
  cidr_block           = "10.0.0.0/20"
  availability_zone_id = "use1-az1"

  tags = {
    Name                     = "receipt-public-az1"
    "kubernetes.io/role/elb" = "1"
  }
}

resource "aws_subnet" "public_az2" {
  vpc_id               = aws_vpc.main.id
  cidr_block           = "10.0.16.0/20"
  availability_zone_id = "use1-az2"

  tags = {
    Name                     = "receipt-public-az2"
    "kubernetes.io/role/elb" = "1"
  }
}

resource "aws_subnet" "private_az1" {
  vpc_id               = aws_vpc.main.id
  cidr_block           = "10.0.128.0/20"
  availability_zone_id = "use1-az1"

  tags = {
    Name                              = "receipt-private-az1"
    "kubernetes.io/role/internal-elb" = "1"
  }
}

resource "aws_subnet" "private_az2" {
  vpc_id               = aws_vpc.main.id
  cidr_block           = "10.0.144.0/20"
  availability_zone_id = "use1-az2"

  tags = {
    Name                              = "receipt-private-az2"
    "kubernetes.io/role/internal-elb" = "1"
  }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "receipt-igw"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "receipt-rtb-public"
  }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.main.id
}

resource "aws_route_table_association" "public_az1" {
  subnet_id      = aws_subnet.public_az1.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "public_az2" {
  subnet_id      = aws_subnet.public_az2.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table" "private_az1" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "receipt-rtb-private-az1"
  }
}

resource "aws_route_table" "private_az2" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "receipt-rtb-private-az2"
  }
}

resource "aws_route_table_association" "private_az1" {
  subnet_id      = aws_subnet.private_az1.id
  route_table_id = aws_route_table.private_az1.id
}

resource "aws_route_table_association" "private_az2" {
  subnet_id      = aws_subnet.private_az2.id
  route_table_id = aws_route_table.private_az2.id
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.us-east-1.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids = [
    aws_route_table.private_az1.id,
    aws_route_table.private_az2.id,
  ]

  tags = {
    Name = "receipt-vpce-s3"
  }
}
