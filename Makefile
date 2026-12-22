CXXFLAGS ?= -O2 -Wall -Wextra -Wpedantic
CPPFLAGS += $(shell pkg-config --cflags bluez hidapi-hidraw)
LDLIBS += $(shell pkg-config --libs bluez hidapi-hidraw)

HEADERS := control.hpp drive.hpp ev3.hpp options.hpp

joyev3: main.cpp $(HEADERS)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++20 -pthread main.cpp -o $@ $(LDLIBS)

tests: tests.cpp $(HEADERS)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -UNDEBUG -std=c++20 tests.cpp -o $@ $(LDLIBS)

.PHONY: test clean
test: joyev3 tests
	./tests

clean:
	rm -f joyev3 tests
