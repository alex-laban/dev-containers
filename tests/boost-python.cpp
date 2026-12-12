#include <boost/python.hpp>

int add(int left, int right) { return left + right; }

struct Counter {
    explicit Counter(int initial) : value(initial) {}
    int increment() { return ++value; }
    int value;
};

BOOST_PYTHON_MODULE(_boost_smoke) {
    using namespace boost::python;
    def("add", add);
    class_<Counter>("Counter", init<int>())
        .def("increment", &Counter::increment);
}
