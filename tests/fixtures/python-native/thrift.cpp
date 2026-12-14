#include "message_types.h"
#include <thrift/protocol/TCompactProtocol.h>
#include <thrift/transport/TBufferTransports.h>
#include <memory>
#include <cassert>

int main() {
    auto buffer = std::make_shared<apache::thrift::transport::TMemoryBuffer>();
    apache::thrift::protocol::TCompactProtocol protocol(buffer);
    fixture::Message input;
    input.__set_number(42);
    input.__set_text("offline");
    input.write(&protocol);
    fixture::Message output;
    output.read(&protocol);
    assert(output.number == 42 && output.text == "offline");
}
