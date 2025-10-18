#!/bin/bash

# Smart Spring Boot Runner with Maven Build Cache Support
# This script replaces 'mvnd spring-boot:run' with a cache-friendly approach

set -e  # Exit on any error

# Configuration - Adjust these to match your project structure
SUBMODULE_DIR="."  # Name of your Spring Boot submodule directory
# MAIN_CLASS="com.example.Application"      # Your Spring Boot main class (optional - Spring Boot can auto-detect)
SPRING_PROFILES=""                        # Optional: spring profiles to activate, e.g., "dev"
# JVM_ARGS="-Xmx512m"                      # Optional: JVM arguments

# Colors for pretty output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}=== Smart Spring Boot Runner ===${NC}"

# Step 1: Run Maven build with cache support
# This will use your maven-build-cache-extension and only rebuild what changed
echo -e "${YELLOW}Building project with Maven cache...${NC}"

# We use 'install' instead of 'package' so all modules are available in local repo
# The -T flag enables parallel builds (adjust 1C to your CPU cores if needed)
# Add -q for quiet mode if you want less output
mvnd clean install -DskipTests -T 2

echo -e "${GREEN}✓ Build complete (with cache)${NC}"

# Step 2: Navigate to the submodule directory
cd "$SUBMODULE_DIR"

# Step 3: Find the built JAR file
# Spring Boot creates an executable JAR in the target directory
JAR_FILE=/home/codespace/spring-petclinic-rest/target/spring-petclinic-rest-3.4.3.jar

if [ -z "$JAR_FILE" ]; then
    echo -e "${RED}Error: Could not find JAR file in target directory${NC}"
    exit 1
fi

echo -e "${YELLOW}Found JAR: $JAR_FILE${NC}"

# Step 4: Launch Spring Boot application
echo -e "${BLUE}Starting Spring Boot application...${NC}"
echo ""

# Build the java command with optional parameters
JAVA_CMD="java $JVM_ARGS"

# Add Spring profiles if specified
if [ ! -z "$SPRING_PROFILES" ]; then
    JAVA_CMD="$JAVA_CMD -Dspring.profiles.active=$SPRING_PROFILES"
fi

# Add main class if specified, otherwise let Spring Boot auto-detect
if [ ! -z "$MAIN_CLASS" ]; then
    JAVA_CMD="$JAVA_CMD -cp $JAR_FILE $MAIN_CLASS"
else
    # Use -jar which works with Spring Boot executable JARs
    JAVA_CMD="$JAVA_CMD -jar $JAR_FILE"
fi

# Execute the application
eval $JAVA_CMD