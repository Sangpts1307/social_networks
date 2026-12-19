<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;

class DatabaseSeeder extends Seeder
{
    public function run(): void
    {
        $this->call(LearningDemoSeeder::class);
        $this->call(KnowledgeDocumentDemoSeeder::class);
        $this->call(KnowledgeLearningContentSeeder::class);
    }
}
