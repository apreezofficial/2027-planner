<?php
declare(strict_types=1);
// Sends due reminders. Run every minute from cPanel > Cron Jobs; never from a browser.
if (isset($_SERVER['REMOTE_ADDR'])) { http_response_code(404); exit; }
define('PLANNER_CRON', true);
require __DIR__ . '/index.php';
