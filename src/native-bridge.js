
var controller = new IntentController();
var chosen = TARGETS.visitor;
var sequence = 0;
controller.selectTarget(chosen.id, chosen.point, chosen.action);
function chooseDevice(name) { controller.stop('device changed'); controller.select(name); sequence=0; }
function chooseTarget(name) { chosen=TARGETS[name]; controller.selectTarget(chosen.id,chosen.point,chosen.action); }
function stopDrive(reason) { controller.stop(reason); }
function step(now, held, connected, actionOverride, source) {
 if(connected) controller.receive({epoch:controller.epoch,seq:sequence++,time:now,source:source || 'native_mac_clutch',held:held,tracked:true,target:chosen.point,targetId:chosen.id,action:actionOverride || chosen.action},now);
 return JSON.stringify(controller.tick(now));
}
function inspectState() { return JSON.stringify(controller.snapshot()); }
function handInput(time,now,held,target,action,source) {
 return controller.receive({epoch:controller.epoch,seq:sequence++,time:time,source:source || 'native_camera_hand',held:held,tracked:true,target:target,targetId:'camera-aim-01',action:action},now);
}
function handTick(now) { return JSON.stringify(controller.tick(now)); }

function trackedInput(time,now,held,target,targetId,action,source) {
 return controller.receive({epoch:controller.epoch,seq:sequence++,time:time,source:source,held:held,tracked:true,target:target,targetId:targetId,action:action},now);
}
