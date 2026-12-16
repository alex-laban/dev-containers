variable "IMAGE_TAG" {
  default = "0.1.0"
}

variable "SOURCE_REVISION" {
  default = "uncommitted"
}

# Separate local tags for a non-native validation build.
variable "TAG_SUFFIX" {
  default = ""
}

group "default" {
  targets = ["dev-base"]
}

target "dev-base" {
  context = "."
  dockerfile = "Dockerfile"
  target = "dev-base"
  tags = ["dev-base:${IMAGE_TAG}${TAG_SUFFIX}"]
  args = {
    IMAGE_VERSION = IMAGE_TAG
    SOURCE_REVISION = SOURCE_REVISION
  }
}

group "python" {
  targets = ["dev-python314", "dev-python314-nogil", "dev-python315", "dev-python315-nogil"]
}

target "dev-python314" {
  inherits = ["dev-base"]
  target = "dev-python"
  tags = ["dev-python:3.14-${IMAGE_TAG}${TAG_SUFFIX}"]
  args = { PYTHON_VERSION = "3.14", PYTHON_VARIANT = "gil" }
}

# Existing CPython 3.14 wheels linked against Boost 1.90.0.
target "dev-python314-boost190" {
  inherits = ["dev-python314"]
  tags = ["dev-python:3.14-boost1.90-${IMAGE_TAG}${TAG_SUFFIX}"]
  args = { BOOST_VERSION = "1.90.0" }
}

target "dev-python314-nogil" {
  inherits = ["dev-base"]
  target = "dev-python"
  tags = ["dev-python:3.14-nogil-${IMAGE_TAG}${TAG_SUFFIX}"]
  args = { PYTHON_VERSION = "3.14", PYTHON_VARIANT = "nogil" }
}

target "dev-python315" {
  inherits = ["dev-base"]
  target = "dev-python"
  tags = ["dev-python:3.15-${IMAGE_TAG}${TAG_SUFFIX}"]
  args = { PYTHON_VERSION = "3.15", PYTHON_VARIANT = "gil" }
}

target "dev-python315-nogil" {
  inherits = ["dev-base"]
  target = "dev-python"
  tags = ["dev-python:3.15-nogil-${IMAGE_TAG}${TAG_SUFFIX}"]
  args = { PYTHON_VERSION = "3.15", PYTHON_VARIANT = "nogil" }
}
