#include <boost/python.hpp>
#include <boost/container/pmr/vector.hpp>
#include <boost/program_options.hpp>

int add(int a, int b) {
    boost::container::pmr::vector<int> values{a, b};
    return values[0] + values[1];
}

int parse_number(const std::string& number) {
    namespace po = boost::program_options;
    po::options_description options;
    options.add_options()("number", po::value<int>());
    po::variables_map values;
    po::store(po::command_line_parser(std::vector<std::string>{"--number", number}).options(options).run(), values);
    po::notify(values);
    return values["number"].as<int>();
}

#ifdef Py_GIL_DISABLED
BOOST_PYTHON_MODULE(native_fixture, boost::python::mod_gil_not_used()) {
#else
BOOST_PYTHON_MODULE(native_fixture) {
#endif
    boost::python::def("add", add);
    boost::python::def("parse_number", parse_number);
}
