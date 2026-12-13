variable "IMAGE_TAG" {
  default = "0.1.0-dev"
}

variable "SOURCE_REVISION" {
  default = "uncommitted"
}

group "default" {
  targets = ["dev-base"]
}

target "dev-base" {
  context = "."
  dockerfile = "Dockerfile"
  target = "dev-base"
  tags = ["dev-base:${IMAGE_TAG}"]
  args = {
    IMAGE_VERSION = IMAGE_TAG
    SOURCE_REVISION = SOURCE_REVISION
  }
}
