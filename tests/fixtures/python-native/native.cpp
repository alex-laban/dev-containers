#include <boost/python.hpp>
#include <boost/container/pmr/vector.hpp>

// Boost.Container (including PMR) is header-only from Boost 1.93 onward.
int add(int a, int b) {
    boost::container::pmr::vector<int> values{a, b};
    return values[0] + values[1];
}

BOOST_PYTHON_MODULE(native_fixture, boost::python::mod_gil_not_used()) {
    boost::python::def("add", add);
}
