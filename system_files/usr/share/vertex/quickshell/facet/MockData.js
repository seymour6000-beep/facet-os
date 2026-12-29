.pragma library
var groups = [
 { name: "Play", facet: "controller", apps: [["Steam","controller"],["Lutris","play"],["Discord","chat"],["Alloy Player","video"],["Night Drive","weather-clear"]] },
 { name: "Make", facet: "palette", apps: [["BandBox","music"],["Alloy Write","list-bullet"],["Alloy Photos","photo"],["Snip","screenshot"]] },
 { name: "Go online", facet: "web", apps: [["Alloy Browser","web"],["Google Chrome","internet"],["Alloy Mail","send"],["KDE Connect","phone"]] },
 { name: "This PC", facet: "display", apps: [["Files","files"],["Store","store"],["Settings","settings"],["Task Manager","activity"],["Terminal","terminal"],["Printers","print"]] }];
var W = "file:///usr/share/wallpapers/";
function games(root) { return [["American Truck Simulator","Today",W+"AlloyRedRock/contents/images/3440x1440.jpg"],["Forza Horizon 5","Yesterday",W+"AlloyNightHaul/contents/images/3440x1440.jpg"],["Valheim","3 days ago",W+"AlloyFirstLight/contents/images/3440x1440.jpg"],["Rocket League","Last week",W+"AlloyHeat/contents/images/3440x1440.jpg"]]; }
var files = [["Invoice.pdf","Documents, 2 hours ago","clipboard"],["Corner Store Girl.bbox","Music, 3 hours ago","music"],["cabin.jpg","Pictures, yesterday","photo"],["Route plan.docx","Documents, 3 days ago","list-bullet"]];
var power = [["Lock","lock"],["Sleep","sleep"],["Restart","restart"],["Shut down","power"]];
