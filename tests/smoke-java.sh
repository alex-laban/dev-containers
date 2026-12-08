#!/bin/sh
set -eu
test "$(id -u)" != 0
test "$(uname -m)" = x86_64
docker info --format '{{.OSType}}' | fgrep -x linux
docker compose version
java -version
java -XshowSettings:properties -version 2>&1 | fgrep 'java.version = 21.0.13.1'
mvn -version
kotlinc -version
test "$(thrift --version)" = "Thrift version 0.22.0"
task_dir="$(mktemp -d)"
trap 'rm -rf "$task_dir"' EXIT
cd "$task_dir"
printf '%s\n' 'class Hello { public static void main(String[] args) { System.out.print("Java OK"); } }' > Hello.java
javac Hello.java
test "$(java Hello)" = 'Java OK'
printf '%s\n' 'fun main() { print("Kotlin OK") }' > Hello.kt
kotlinc Hello.kt -include-runtime -d hello.jar
test "$(java -jar hello.jar)" = 'Kotlin OK'
