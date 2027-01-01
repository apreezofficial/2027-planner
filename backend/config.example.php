<?php
// Copy outside the entire public document root as planner-config.php.
return [
    'PLANNER_SERVER_SECRET' => '', // openssl rand -hex 32; keep stable
    'PLANNER_STORAGE' => '/absolute/private/path/planner-db',
    'PLANNER_WEB_URL' => 'http://localhost:3000/',
    'PLANNER_ORIGINS' => 'http://localhost:3000',
    'GOOGLE_CLIENT_ID' => '',
    'GOOGLE_CLIENT_SECRET' => '',
    'GOOGLE_REDIRECT_URI' => 'http://localhost:8000/callback.php',
    'GROQ_API_KEY' => '', // console.groq.com/keys
    'AI_DAILY_LIMIT' => '40', // planning messages per account per day
];
