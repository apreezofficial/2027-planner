<?php
declare(strict_types=1);

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');
header('X-Content-Type-Options: nosniff');
header('Vary: Origin');

function respond(int $status, array $body): never {
    http_response_code($status);
    echo json_encode($body, JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
    exit;
}

$origin = $_SERVER['HTTP_ORIGIN'] ?? '';
$allowedOrigins = array_map('trim', explode(',', getenv('PLANNER_ORIGINS') ?: 'http://localhost:3000'));
if ($origin !== '') {
    if (!in_array($origin, $allowedOrigins, true)) respond(403, ['error' => 'Origin not allowed']);
    header('Access-Control-Allow-Origin: ' . $origin);
    header('Access-Control-Allow-Methods: GET, PUT, OPTIONS');
    header('Access-Control-Allow-Headers: Authorization, Content-Type');
}
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
if ($method === 'OPTIONS') { http_response_code(204); exit; }
if (!in_array($method, ['GET', 'PUT'], true)) {
    header('Allow: GET, PUT, OPTIONS');
    respond(405, ['error' => 'Method not allowed']);
}

$authorization = $_SERVER['HTTP_AUTHORIZATION'] ?? '';
if (!preg_match('/^Bearer ([A-Za-z0-9_-]{32,128})$/D', $authorization, $match)) {
    respond(401, ['error' => 'A private sync key is required']);
}
$secret = getenv('PLANNER_SERVER_SECRET');
if (!$secret || strlen($secret) < 32) respond(503, ['error' => 'Server configuration required']);
$dir = getenv('PLANNER_STORAGE') ?: dirname(__DIR__) . '/storage';
if (!is_dir($dir) && !@mkdir($dir, 0700, true) && !is_dir($dir)) respond(503, ['error' => 'Storage unavailable']);
$resolved = realpath($dir);
$public = realpath(__DIR__);
if ($resolved === false || $public === false || $resolved === $public || str_starts_with($resolved, $public . DIRECTORY_SEPARATOR)) {
    respond(503, ['error' => 'Storage must be outside the public directory']);
}
$path = $resolved . DIRECTORY_SEPARATOR . hash_hmac('sha256', $match[1], $secret) . '.json';
const MAX_BYTES = 2097152;
function validDate(mixed $d): bool {
    if (!is_string($d) || !preg_match('/^(\d{4})-(\d{2})-(\d{2})$/D', $d, $p)) return false;
    return checkdate((int)$p[2], (int)$p[3], (int)$p[1]) && $d >= '2026-12-27' && $d <= '2028-01-02';
}
function integerRange(mixed $v, int $min, int $max): bool { return is_int($v) && $v >= $min && $v <= $max; }
function validText(mixed $v): bool { return is_string($v) && strlen($v) <= 65536; }
function optional(array $item, string $field, callable $test): bool { return !isset($item[$field]) || $test($item[$field]); }
function validPlanner(mixed $d): bool {
    if (!is_array($d) || ($d['app'] ?? null) !== 'planner-2027' || ($d['version'] ?? null) !== 1 || !is_array($d['settings'] ?? null)) return false;
    $s = $d['settings'];
    if (!optional($s, 'look', fn($v) => in_array($v, ['system','light','dark'], true)) ||
        !optional($s, 'accent', fn($v) => integerRange($v, 0, 4294967295)) ||
        !optional($s, 'paper', fn($v) => integerRange($v, 0, 5)) ||
        !optional($s, 'view', fn($v) => integerRange($v, 0, 3)) ||
        !optional($s, 'sundayStart', 'is_bool') || !optional($s, 'h24', 'is_bool')) return false;
    foreach (['entries', 'goals', 'habits'] as $collection) {
        if (!is_array($d[$collection] ?? null) || !array_is_list($d[$collection])) return false;
        $ids = [];
        foreach ($d[$collection] as $item) {
            if (!is_array($item) || !validText($item['id'] ?? null) || $item['id'] === '' || isset($ids[$item['id']])) return false;
            $ids[$item['id']] = true;
            if ($collection === 'entries') {
                if (!validText($item['title'] ?? null) || !validDate($item['date'] ?? null) ||
                    !in_array($item['type'] ?? null, ['task','event','note'], true) ||
                    !optional($item, 'body', 'validText') || !optional($item,'done','is_bool') ||
                    !optional($item,'start',fn($v)=>integerRange($v,0,1439)) ||
                    !optional($item,'end',fn($v)=>integerRange($v,0,1440)) ||
                    !optional($item,'color',fn($v)=>integerRange($v,0,5)) ||
                    !optional($item,'remind',fn($v)=>integerRange($v,0,10080))) return false;
            } elseif ($collection === 'goals') {
                if (!validText($item['title'] ?? null) || !optional($item,'month',fn($v)=>integerRange($v,1,12)) || !optional($item,'done','is_bool')) return false;
                if (!optional($item,'steps',fn($v)=>is_array($v)&&array_is_list($v))) return false;
                foreach (($item['steps'] ?? []) as $step) {
                    if (!is_array($step)||!validText($step['title']??null)||!optional($step,'done','is_bool')) return false;
                }
            } else {
                if (!validText($item['name'] ?? null) || !optional($item,'color',fn($v)=>integerRange($v,0,5)) ||
                    !is_array($item['days'] ?? null) || !array_is_list($item['days']) || count($item['days']) === 0 ||
                    !is_array($item['log'] ?? null) || !array_is_list($item['log'])) return false;
                foreach ($item['days'] as $day) if (!integerRange($day,1,7)) return false;
                foreach ($item['log'] as $day) if (!validDate($day)) return false;
            }
        }
    }
    return true;
}

if ($method === 'GET') {
    if (!is_file($path)) respond(404, ['error' => 'No backup yet']);
    $bytes = @file_get_contents($path, false, null, 0, MAX_BYTES + 1);
    if ($bytes === false || strlen($bytes) > MAX_BYTES) respond(500, ['error' => 'Could not read backup']);
    echo $bytes;
    exit;
}

if ((int)($_SERVER['CONTENT_LENGTH'] ?? 0) > MAX_BYTES) respond(413, ['error' => 'Backup exceeds 2 MB']);
$raw = file_get_contents('php://input', false, null, 0, MAX_BYTES + 1);
if ($raw === false || strlen($raw) > MAX_BYTES) respond(413, ['error' => 'Backup exceeds 2 MB']);
try { $data = json_decode($raw, true, 64, JSON_THROW_ON_ERROR); }
catch (JsonException) { respond(400, ['error' => 'Invalid JSON']); }
if (!validPlanner($data)) respond(422, ['error' => 'Invalid planner backup']);

// Write a complete new file, then atomically rename it. Readers never see partial JSON.
$tmp = tempnam($resolved, '.backup-');
if ($tmp === false) respond(500, ['error' => 'Could not save backup']);
chmod($tmp, 0600);
if (file_put_contents($tmp, $raw, LOCK_EX) !== strlen($raw) || !rename($tmp, $path)) {
    @unlink($tmp);
    respond(500, ['error' => 'Could not save backup']);
}
respond(200, ['saved' => true]);
