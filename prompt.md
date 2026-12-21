in a game redrawing gui 30 times per second might be OK. but in a desktop office app you only need to draw when an event happens. much cheaper. i this possible with silky? 

try to create a new "example" in ./examples/eventbased/ . This example will print "redrawn" each time the frame is redrawn. and it will count total number of redraws per second, and show in its gui. the gui should have the controls in the basicwindow example (i already copied it). i added a TODO to simulate async event, e.g. sleep random micro seconds.

