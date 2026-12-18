<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;

class EnterpriseActivityNotificationSeeder extends Seeder
{
    public function run(): void
    {
        $org = '10000000-0000-4000-8000-000000000001';
        for ($i = 1; $i <= 120; $i++) {
            $recipient = sprintf('35000000-0000-4000-8000-%012d', (($i * 7) % 84) + 1);
            $post = sprintf('65000000-0000-4000-8000-%012d', $i);
            DB::table('notifications')->insertOrIgnore([
                'id'=>sprintf('95000000-0000-4000-8000-%012d', $i), 'organization_id'=>$org,
                'recipient_user_id'=>$recipient, 'notification_type'=>'post_comment', 'priority'=>'normal',
                'title'=>'Bài viết của bạn có thảo luận mới',
                'body'=>'Đồng nghiệp đã phản hồi bài viết trong kênh nội bộ.',
                'source_service'=>'social', 'source_type'=>'post', 'source_id'=>$post,
                'action_url'=>'/social/posts/'.$post, 'created_at'=>now()->subHours($i * 3)->addMinutes(12),
            ]);
        }
    }
}
