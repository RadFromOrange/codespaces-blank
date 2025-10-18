#!/bin/bash

# Smart Spring Boot Runner with Maven Build Cache Support (Exploded Format)
# This script replaces 'mvn spring-boot:run' using exploded classes for faster development

set -e  # Exit on any error

# Configuration - Adjust these to match your project structure
SUBMODULE_DIR="."  # Use "." for single module, or specify submodule directory name
MAIN_CLASS=""      # Leave empty for auto-detection, or specify like "com.example.Application"
SPRING_PROFILES=""                        # Optional: spring profiles to activate, e.g., "dev"
JVM_ARGS="-Xmx512m"                      # Optional: JVM arguments
DEVTOOLS_ENABLED="true"                   # Set to "false" to disable DevTools support
AUTO_RECOMPILE="true"                     # Set to "false" to disable automatic recompilation on file changes

# Colors for pretty output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo -e "${BLUE}=== Smart Spring Boot Runner (Exploded Mode) ===${NC}"

# Step 1: Run Maven compile with cache support
echo -e "${YELLOW}Building project with Maven cache (exploded format)...${NC}"
mvn process-classes -pl "$SUBMODULE_DIR" -am -DskipTests -T 1C

echo -e "${GREEN}✓ Build complete (with cache, exploded format)${NC}"

# Step 2: Navigate to the submodule directory
cd "$SUBMODULE_DIR"

# Step 3: Verify that target/classes exists
if [ ! -d "target/classes" ]; then
    echo -e "${RED}Error: target/classes directory not found${NC}"
    exit 1
fi

echo -e "${YELLOW}Using exploded classes from: target/classes${NC}"

# Step 4: Build the classpath
echo -e "${YELLOW}Resolving dependencies...${NC}"
CLASSPATH="target/classes"
DEP_CLASSPATH=$(mvn -q exec:exec -Dexec.executable=echo -Dexec.args="%classpath" 2>/dev/null || \
                mvn -q dependency:build-classpath -DincludeScope=runtime -Dmdep.outputFile=/dev/stdout 2>/dev/null)

if [ -n "$DEP_CLASSPATH" ]; then
    CLASSPATH="$CLASSPATH:$DEP_CLASSPATH"
fi

# Step 5: Launch Spring Boot application from exploded classes
echo -e "${BLUE}Starting Spring Boot application from exploded classes...${NC}"

if [ "$DEVTOOLS_ENABLED" = "true" ]; then
    echo -e "${GREEN}DevTools support: enabled (will auto-restart on recompile)${NC}"
fi

# Auto-detect main class if not specified
if [ -z "$MAIN_CLASS" ]; then
    echo -e "${YELLOW}Auto-detecting Spring Boot main class...${NC}"
    
    # Method 1: Try to extract from Maven properties
    DETECTED=$(mvn help:evaluate -Dexpression=start-class -q -DforceStdout 2>/dev/null)
    if [[ "$DETECTED" =~ ^[a-zA-Z][a-zA-Z0-9_.]*$ ]]; then
        MAIN_CLASS="$DETECTED"
        echo -e "${GREEN}Detected from Maven property: $MAIN_CLASS${NC}"
    fi
    
    # Method 2: Search for @SpringBootApplication in source files
    if [ -z "$MAIN_CLASS" ]; then
        echo -e "${YELLOW}Searching source files for @SpringBootApplication...${NC}"
        MAIN_CLASS=$(find src/main/java -type f -name "*.java" -exec grep -l "@SpringBootApplication" {} \; 2>/dev/null | head -n 1 | \
                     sed 's|src/main/java/||;s|\.java$||;s|/|.|g')
    fi
    
    # Method 3: Look for typical Spring Boot naming patterns
    if [ -z "$MAIN_CLASS" ]; then
        echo -e "${YELLOW}Looking for *Application.java files...${NC}"
        MAIN_CLASS=$(find src/main/java -type f \( -name "*Application.java" -o -name "*App.java" \) 2>/dev/null | head -n 1 | \
                     sed 's|src/main/java/||;s|\.java$||;s|/|.|g')
    fi
    
    # Final validation
    if [ -z "$MAIN_CLASS" ]; then
        echo -e "${RED}Error: Could not auto-detect main class.${NC}"
        echo -e "${YELLOW}Please set MAIN_CLASS variable at the top of this script.${NC}"
        exit 1
    fi
    echo -e "${GREEN}Found main class: $MAIN_CLASS${NC}"
fi

# Build the java command
JAVA_CMD="java $JVM_ARGS"

if [ -n "$SPRING_PROFILES" ]; then
    JAVA_CMD="$JAVA_CMD -Dspring.profiles.active=$SPRING_PROFILES"
fi

# If auto-recompile is enabled, start a background file watcher
if [ "$AUTO_RECOMPILE" = "true" ]; then
    echo -e "${GREEN}Starting file watcher for automatic recompilation...${NC}"
    
    if command -v inotifywait &> /dev/null; then
        echo -e "${BLUE}Using inotifywait for file monitoring${NC}"
        
        while true; do
            inotifywait -r -e modify,create,delete --include '.*\.(java|properties)$' src/ 2>/dev/null
            sleep 1
            echo -e "\n${YELLOW}[File Watcher] Detected changes, recompiling...${NC}"
            mvn compile -pl "$SUBMODULE_DIR" -am -q -DskipTests
            if [ $? -eq 0 ]; then
                echo -e "${GREEN}[File Watcher] ✓ Recompilation complete${NC}"
            else
                echo -e "${RED}[File Watcher] ✗ Compilation failed${NC}"
            fi
        done &
        
        WATCHER_PID=$!
        
    elif command -v fswatch &> /dev/null; then
        echo -e "${BLUE}Using fswatch for file monitoring${NC}"
        
        fswatch -o -r --include '.*\.(java|properties)$' src/ | while read num; do
            sleep 1
            echo -e "\n${YELLOW}[File Watcher] Detected changes, recompiling...${NC}"
            mvn compile -pl "$SUBMODULE_DIR" -am -q -DskipTests
            if [ $? -eq 0 ]; then
                echo -e "${GREEN}[File Watcher] ✓ Recompilation complete${NC}"
            else
                echo -e "${RED}[File Watcher] ✗ Compilation failed${NC}"
            fi
        done &
        
        WATCHER_PID=$!
        
    else
        echo -e "${YELLOW}Warning: No file watcher available${NC}"
        echo -e "${YELLOW}Install inotify-tools (Linux) or fswatch (Mac) for automatic recompilation${NC}"
        WATCHER_PID=""
    fi
    
    if [ -n "$WATCHER_PID" ]; then
        cleanup_watcher() {
            echo -e "\n${YELLOW}Stopping file watcher...${NC}"
            kill $WATCHER_PID 2>/dev/null
            exit
        }
        trap cleanup_watcher SIGINT SIGTERM
        
        echo -e "${GREEN}File watcher active - edit .java or .properties files to trigger recompilation${NC}"
    fi
    echo ""
fi

echo -e "${BLUE}Executing: java -cp [classpath] $MAIN_CLASS${NC}"
echo ""

eval "$JAVA_CMD -cp \"$CLASSPATH\" $MAIN_CLASS"