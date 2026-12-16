set(EXTRA_SRC)
if(BUILD_TESTING)
	list(APPEND EXTRA_SRC
		ADSBVehicleManagerTest.cc
		ADSBVehicleManagerTest.h
	)
endif()

add_library(ADSB
	ADSBVehicle.cc
	ADSBVehicle.h
	ADSBVehicleManager.cc
	ADSBVehicleManager.h
	${EXTRA_SRC}
)

target_link_libraries(ADSB
	PUBLIC
		qgc
)

target_include_directories(ADSB
	PUBLIC
		${CMAKE_CURRENT_SOURCE_DIR}
	)


