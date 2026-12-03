<?php
header('Content-Type: text/plain; charset=utf-8');
if (($_GET['k'] ?? '') !== 'probe-9f2c1') { http_response_code(404); exit; }
$out = [];
$out['php'] = PHP_VERSION;
$out['sapi'] = PHP_SAPI;
$out['os'] = php_uname('s') . ' ' . php_uname('r') . ' ' . php_uname('m');
$out['disable_functions'] = ini_get('disable_functions');
$out['max_execution_time'] = ini_get('max_execution_time');
$out['memory_limit'] = ini_get('memory_limit');
$out['sys_temp'] = sys_get_temp_dir();
foreach (['exec','shell_exec','proc_open','popen','system','passthru','pcntl_exec'] as $f) {
    $out['fn_' . $f] = function_exists($f) ? 'yes' : 'no';
}
$out['disk_free'] = @disk_free_space(__DIR__);
$out['disk_total'] = @disk_total_space(__DIR__);
$out['cpu'] = @file_get_contents('/proc/cpuinfo') ? substr_count(@file_get_contents('/proc/cpuinfo'), 'processor') : 'n/a';
$out['meminfo'] = @file_get_contents('/proc/meminfo') ? trim(strtok(@file_get_contents('/proc/meminfo'), "\n")) : 'n/a';
foreach ($out as $k => $v) { echo $k, ': ', is_scalar($v) ? $v : json_encode($v), "\n"; }
