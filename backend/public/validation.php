<?php
declare(strict_types=1);
if (!defined('PLANNER_BOOTSTRAP')) { http_response_code(404); exit; }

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

