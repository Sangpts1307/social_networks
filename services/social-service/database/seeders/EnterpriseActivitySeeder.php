<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;

class EnterpriseActivitySeeder extends Seeder
{
    public function run(): void
    {
        $org = '10000000-0000-4000-8000-000000000001';
        $channels = DB::table('social_channels')->where('organization_id', $org)->pluck('id', 'code');
        if ($channels->count() < 6) throw new \RuntimeException('Run SocialDemoSeeder first.');
        $topics = [
            ['general','Cập nhật hoạt động tuần','Các nhóm cập nhật tiến độ, trở ngại và kế hoạch tuần tới tại kênh này. Vui lòng ghi rõ người phụ trách và thời hạn.'],
            ['tech-architecture','Chia sẻ kinh nghiệm triển khai','Nhóm kỹ thuật tổng hợp bài học từ đợt triển khai vừa qua: kiểm tra quyền truy cập, theo dõi lỗi và tài liệu vận hành.'],
            ['ai-knowledge','Tài liệu tri thức cần rà soát','Mời các chuyên gia kiểm tra nội dung, nguồn tham khảo và phiên bản trước khi gửi duyệt công bố trong thư viện.'],
            ['hr-culture','Hoạt động gắn kết đội ngũ','Phòng Nhân sự ghi nhận đề xuất cho buổi sinh hoạt nội bộ và chương trình hỗ trợ nhân viên mới.'],
            ['business-sales','Thông tin khách hàng và phối hợp','Nhóm kinh doanh chia sẻ câu hỏi thường gặp; các bộ phận liên quan cập nhật câu trả lời đã được xác nhận.'],
            ['life-sharing','Góc chia sẻ cuối tuần','Mọi người có thể giới thiệu sách, khóa học hoặc kinh nghiệm làm việc hữu ích cho đồng nghiệp.'],
        ];
        $replies = ['Mình đã ghi nhận và sẽ cập nhật tiến độ trong tuần này.','Cảm ơn bạn, nhóm mình sẽ kiểm tra thêm trước khi xác nhận.','Nội dung hữu ích, mình đã lưu để trao đổi với cả nhóm.','Mình bổ sung phần hướng dẫn và nguồn tham khảo vào tài liệu liên quan.'];
        $now = now();
        for ($i = 1; $i <= 120; $i++) {
            [$channelCode, $title, $body] = $topics[($i - 1) % count($topics)];
            $author = sprintf('35000000-0000-4000-8000-%012d', (($i * 7) % 84) + 1);
            $postId = sprintf('65000000-0000-4000-8000-%012d', $i);
            $date = $now->copy()->subHours($i * 3);
            DB::table('channel_members')->insertOrIgnore(['id'=>sprintf('66000000-0000-4000-8000-%012d', $i), 'channel_id'=>$channels[$channelCode], 'user_id'=>$author, 'member_role'=>'member', 'membership_status'=>'active', 'joined_at'=>$date, 'created_at'=>$date, 'updated_at'=>$date]);
            DB::table('posts')->insertOrIgnore(['id'=>$postId, 'organization_id'=>$org, 'channel_id'=>$channels[$channelCode], 'author_user_id'=>$author, 'post_type'=>'update', 'title'=>$title.' #'.sprintf('%03d', $i), 'body_markdown'=>$body, 'body_plaintext'=>$body, 'visibility'=>'organization', 'publication_status'=>'published', 'moderation_status'=>'clear', 'published_at'=>$date, 'created_by_user_id'=>$author, 'created_at'=>$date, 'updated_at'=>$date]);
            for ($j = 1; $j <= 2; $j++) {
                $person = sprintf('35000000-0000-4000-8000-%012d', (($i * 7 + $j * 11) % 84) + 1);
                DB::table('post_comments')->insertOrIgnore(['id'=>sprintf('67000000-0000-4000-8000-%012d', $i * 10 + $j), 'organization_id'=>$org, 'post_id'=>$postId, 'author_user_id'=>$person, 'body_markdown'=>$replies[($i + $j) % 4], 'body_plaintext'=>$replies[($i + $j) % 4], 'status'=>'published', 'moderation_status'=>'clear', 'created_at'=>$date->copy()->addMinutes($j * 12), 'updated_at'=>$date->copy()->addMinutes($j * 12)]);
            }
            for ($j = 1; $j <= 4; $j++) {
                $person = sprintf('35000000-0000-4000-8000-%012d', (($i * 7 + $j * 13) % 84) + 1);
                DB::table('post_reactions')->insertOrIgnore(['id'=>sprintf('68000000-0000-4000-8000-%012d', $i * 10 + $j), 'post_id'=>$postId, 'user_id'=>$person, 'reaction_type'=>'like', 'created_at'=>$date, 'updated_at'=>$date]);
            }
            DB::table('post_stats')->insertOrIgnore(['post_id'=>$postId, 'view_count'=>8 + ($i % 31), 'reaction_count'=>4, 'comment_count'=>2, 'share_count'=>0, 'save_count'=>0, 'last_interaction_at'=>$date, 'updated_at'=>$date]);
        }
    }
}
