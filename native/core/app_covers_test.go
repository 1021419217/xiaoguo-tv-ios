package core

import "testing"

func TestNormalizeCoverURLForCache(t *testing.T) {
	tests := []struct {
		name string
		in   string
		want string
	}{
		{
			name: "Pornhub 列表页 hdnea 签名剥离",
			in:   "https://pix-fl.phncdn.com/c6531/videos/202611/22/70151815/original_70151815.mp4/plain/ex:1:no/bg:0:0:0/rs:fit:320:180/vts:900?hdnea=st=1797528074~exp=1797614474~hdl=-1~hmac=abc123",
			want: "https://pix-fl.phncdn.com/c6531/videos/202611/22/70151815/original_70151815.mp4/plain/ex:1:no/bg:0:0:0/rs:fit:320:180/vts:900",
		},
		{
			name: "Pornhub 详情页 hash+validto 签名剥离",
			in:   "https://pix-cdn77.phncdn.com/c6531/videos/202611/22/70151815/original_70151815.mp4/plain/ex:1:no/bg:0:0:0/rs:fit:640:360/vts:900?hash=54EnHj2uSc7HHipxQuj9ZAUeoLk=&validto=1797615048",
			want: "https://pix-cdn77.phncdn.com/c6531/videos/202611/22/70151815/original_70151815.mp4/plain/ex:1:no/bg:0:0:0/rs:fit:640:360/vts:900",
		},
		{
			name: "普通无签名 URL 原样返回",
			in:   "https://cdn.example.com/cover/12345.jpg",
			want: "https://cdn.example.com/cover/12345.jpg",
		},
		{
			name: "普通 query 参数保留不误伤",
			in:   "https://cdn.example.com/cover/12345.jpg?w=320&h=180&token=signed",
			want: "https://cdn.example.com/cover/12345.jpg?h=180&w=320",
		},
		{
			name: "单独 hash 不剥离（可能是图片标识）",
			in:   "https://cdn.example.com/cover/abc?hash=identifier",
			want: "https://cdn.example.com/cover/abc?hash=identifier",
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := normalizeCoverURLForCache(tt.in); got != tt.want {
				t.Errorf("normalizeCoverURLForCache() = %q, want %q", got, tt.want)
			}
		})
	}
}

func TestNormalizeCoverURLSignatureChangesHitSameKey(t *testing.T) {
	// 同一视频详情页两次抓取，仅签名不同，归一化后必须完全一致（命中同一缓存）
	a := "https://pix-cdn77.phncdn.com/c6531/videos/202611/22/70151815/original_70151815.mp4/plain/ex:1:no/bg:0:0:0/rs:fit:640:360/vts:900?hash=54EnHj2uSc7HHipxQuj9ZAUeoLk=&validto=1797615048"
	b := "https://pix-cdn77.phncdn.com/c6531/videos/202611/22/70151815/original_70151815.mp4/plain/ex:1:no/bg:0:0:0/rs:fit:640:360/vts:900?hash=OHX4G917EB4CJvHSzKfiyV-jxJ4=&validto=1797615051"
	if normalizeCoverURLForCache(a) != normalizeCoverURLForCache(b) {
		t.Error("不同签名的同一封面归一化后应相等，否则缓存仍无法命中")
	}
}
