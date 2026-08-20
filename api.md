# F2 视频库 API 文档

服务地址（示例，按你的环境）：
```
http://192.168.1.25:8100
```
> 说明：`192.168.1.25` 为服务主机 IP，`8100` 为 docker 宿主映射端口（compose 中 `8100:8000`）。所有业务接口统一前缀 `/api/v1`，除登录外均需携带登录后获得的 token。

---

## 通用约定

- **鉴权**：除「登录」外，每个请求都必须在 Header 携带
  ```
  Authorization: Bearer <token>
  ```
- **分页参数**（列表接口通用）：
  - `page`：页码，从 1 开始，默认 `1`
  - `size`：每页条数，默认 `20`
- **模糊筛选**：`keyword`，对名称/描述做 `LIKE %keyword%` 匹配
- **时间筛选**：
  - 视频：`start_date` / `end_date`，按作品发布时间（`create_time` 前 10 位 `YYYY-MM-DD`）筛选
  - 收藏/喜欢：`start_date` / `end_date`，按收藏/点赞时间（`created_at` 前 10 位）筛选
  - 均传 `YYYY-MM-DD`，一端可省略
- **返回结构**：
  - 列表接口：`{ "items": [...], "total": <总条数> }`
  - 视频类列表额外带 `base`（存储根 URL，用于拼接视频/封面完整地址）

---

## 1. 登录接口

获取访问令牌（token），后续接口都靠它鉴权。

**POST** `/api/v1/auth/login`

请求体（JSON）：

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| username | string | 是 | 用户名 |
| password | string | 是 | 密码 |

示例：

```bash
curl -X POST http://192.168.1.25:8100/api/v1/auth/login \
  -H "Content-Type: application/json" \
  -d '{"username":"admin","password":"123456"}'
```

成功响应：

```json
{
  "token": "<JWT_TOKEN>",
  "user": { "id": 1, "username": "admin", "created_at": "..." }
}
```

> 后续所有请求带上：`Authorization: Bearer <token>`

---

## 2. 随机视频获取接口

随机返回视频记录；支持分页、分类、模糊、时间筛选。

**GET** `/api/v1/registry/videos/random`

请求参数（Query）：

| 参数 | 类型 | 必填 | 默认 | 说明 |
|---|---|---|---|---|
| page | int | 否 | 1 | 页码 |
| size | int | 否 | 20 | 每页条数 |
| type_id | int | 否 | - | 分类 ID（见下方分类列表） |
| keyword | string | 否 | - | 模糊匹配昵称/描述 |
| start_date | string | 否 | - | 起始日期 `YYYY-MM-DD`（按作品发布时间） |
| end_date | string | 否 | - | 结束日期 `YYYY-MM-DD` |

示例：

```bash
# 随机取一页（含筛选）
curl "http://192.168.1.25:8100/api/v1/registry/videos/random?page=1&size=20&type_id=2&keyword=舞蹈&start_date=2026-08-01&end_date=2026-08-31" \
  -H "Authorization: Bearer <token>"
```

成功响应：

```json
{
  "items": [
    {
      "id": 1,
      "aweme_id": "7673450589062694272",
      "aweme_type": 0,
      "create_time": "2026-08-13 17-47-20",
      "desc": "我不是她_#鸭子舞",
      "nickname": "圆溜溜啊圆",
      "sec_user_id": "",
      "video_play_addr": "自下载/xxx.mp4",
      "cover": "自下载/xxx.jpg",
      "type_id": 1,
      "type_name": "自下载",
      "source_path": "自下载/xxx.mp4",
      "created_at": "2026-08-20 ...",
      "liked": true,
      "favorited": false
    }
  ],
  "base": "http://192.168.1.25:8100/... ",
  "total": 1853
}
```

> 取封面/播放大图：完整地址 = `base` + `/` + `cover`（或 `video_play_addr`），路径各段需 URL 编码。
> 说明：随机排序 + 分页时，翻页每次结果是随机的；如需固定顺序，用下方「3.2 视频列表（非随机）」。
> `liked`：当前登录用户是否已点赞该视频；`favorited`：当前登录用户是否已收藏该视频（在任一收藏文件夹中）。
> 收藏文件夹内视频、我的喜欢 列表同样返回这两个字段。

### 2.1 视频列表（非随机，便于翻页浏览）

**GET** `/api/v1/registry/records`

参数与上面相同，额外支持 `random=1`（传 1 即随机、缺省按 id 倒序）。返回结构同上。

---

## 3. 分类

> 分类 ID 固定：`1 自下载 / 2 批量下载 / 3 电报 / 4 Ai视频 / 5 风景 / 6 录屏`
> 分类接口会返回**每个分类各自的登记条数**。

**GET** `/api/v1/registry/categories`

示例：

```bash
curl http://192.168.1.25:8100/api/v1/registry/categories -H "Authorization: Bearer <token>"
```

成功响应：

```json
{
  "items": [
    { "id": 1, "name": "自下载", "nas_url": "自下载", "count": 21 },
    { "id": 2, "name": "批量下载", "nas_url": "抖音", "count": 1718 },
    { "id": 3, "name": "电报", "nas_url": "电报", "count": 105 }
  ]
}
```

> `nas_url`：该分类在 NAS 存储根下的目录；`count`：已登记的视频条数。前端拿到此接口就能展示「每个分类有多少条」。

---

## 4. 收藏文件夹接口

### 4.1 获取收藏文件夹列表

**GET** `/api/v1/favorite-folders`

```bash
curl http://192.168.1.25:8100/api/v1/favorite-folders -H "Authorization: Bearer <token>"
```

成功响应：

```json
{
  "items": [
    { "id": 1, "user_id": 1, "name": "我的收藏夹", "cover": "自下载/xxx.jpg", "created_at": "..." }
  ]
}
```

### 4.2 新建收藏文件夹

**POST** `/api/v1/favorite-folders`

请求体（JSON）：

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| name | string | 是 | 文件夹名 |

```bash
curl -X POST http://192.168.1.25:8100/api/v1/favorite-folders \
  -H "Authorization: Bearer <token>" -H "Content-Type: application/json" \
  -d '{"name":"我的收藏夹"}'
```

成功响应：

```json
{ "ok": true, "folder_id": 1 }
```

### 4.3 删除收藏文件夹

**DELETE** `/api/v1/favorite-folders/{folder_id}`

```bash
curl -X DELETE http://192.168.1.25:8100/api/v1/favorite-folders/1 -H "Authorization: Bearer <token>"
```

成功响应：`{ "ok": true }`

---

## 5. 获取指定收藏文件夹内的收藏视频

**GET** `/api/v1/favorite-folders/{folder_id}/items`

请求参数（Query）：

| 参数 | 类型 | 必填 | 默认 | 说明 |
|---|---|---|---|---|
| page | int | 否 | 1 | 页码 |
| size | int | 否 | 20 | 每页条数 |
| keyword | string | 否 | - | 模糊匹配收藏项名称 |
| start_date | string | 否 | - | 按收藏时间 `YYYY-MM-DD` 起 |
| end_date | string | 否 | - | 按收藏时间 `YYYY-MM-DD` 止 |

```bash
curl "http://192.168.1.25:8100/api/v1/favorite-folders/1/items?page=1&size=20&keyword=舞蹈" \
  -H "Authorization: Bearer <token>"
```

成功响应：

```json
{
  "items": [
    {
      "id": 1,
      "name": "圆溜溜啊圆 我不是她_#鸭子舞",
      "folder_id": 1,
      "user_id": 1,
      "video_record_id": "7673450589062694272",
      "cover": "自下载/xxx.jpg",
      "created_at": "2026-08-20 16:59:00",
      "liked": true,
      "favorited": true
    }
  ],
  "total": 1
}
```

> `video_record_id` 对应视频记录的 `aweme_id`，可用于跳转到视频详情。
> `liked`：当前用户是否已点赞；`favorited`：当前用户是否已收藏（在本文件夹内恒为 true）。

---

## 6. 获取我的喜欢数据

### 6.1 我的喜欢列表

**GET** `/api/v1/like-items`

请求参数（Query）：与「收藏文件夹内视频」相同（`page`/`size`/`keyword`/`start_date`/`end_date`）。

```bash
curl "http://192.168.1.25:8100/api/v1/like-items?page=1&size=20&keyword=舞蹈" \
  -H "Authorization: Bearer <token>"
```

成功响应：

```json
{
  "items": [
    {
      "id": 1,
      "user_id": 1,
      "name": "圆溜溜啊圆 我不是她_#鸭子舞",
      "cover": "自下载/xxx.jpg",
      "video_record_id": "7673450589062694272",
      "created_at": "2026-08-20 16:59:00",
      "liked": true,
      "favorited": false
    }
  ],
  "total": 1
}
```

> `liked`：当前用户是否已点赞（在本列表内恒为 true）；`favorited`：当前用户是否已收藏。

### 6.2 添加喜欢（点赞）

**POST** `/api/v1/like-items`

请求体（JSON）：

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| video_record_id | string | 是 | 视频记录的 `aweme_id` |

```bash
curl -X POST http://192.168.1.25:8100/api/v1/like-items \
  -H "Authorization: Bearer <token>" -H "Content-Type: application/json" \
  -d '{"video_record_id":"7673450589062694272"}'
```

成功响应：`{ "ok": true }`

### 6.3 取消喜欢

**DELETE** `/api/v1/like-items/{video_record_id}`

```bash
curl -X DELETE http://192.168.1.25:8100/api/v1/like-items/7673450589062694272 \
  -H "Authorization: Bearer <token>"
```

成功响应：`{ "ok": true }`

---

## 附：收藏/点赞（配套写入）

| 功能 | 方法 | 路径 |
|---|---|---|
| 收藏视频到文件夹 | POST | `/api/v1/favorite-items`，body：`{"folder_id": <id>, "video_record_id": "<aweme_id>"}` |
| 删除收藏视频 | DELETE | `/api/v1/favorite-items/{item_id}` |

> 说明：收藏视频名称会自动取该视频的「昵称 + 描述」；写入时若该视频是文件夹里最新加入的，会同步更新文件夹的封面图。

---

## 7. 文件代理接口（视频/封面）

> **安全说明**：前端通过此接口访问视频和封面，无需暴露后端 WebDAV/NAS 的账号密码。

### 7.1 代理获取文件

**GET** `/api/v1/proxy/file`

请求参数（Query）：

| 参数 | 类型 | 必填 | 说明 |
|---|---|---|---|
| path | string | 是 | 文件相对路径（如 `抖音/xxx.mp4` 或 `自下载/xxx.jpg`） |

```bash
# 获取封面
curl "http://192.168.1.25:8100/api/v1/proxy/file?path=%E6%8A%96%E9%9F%B3%2Fxxx.jpg&token=<TOKEN>" \
  -o cover.jpg

# 获取视频（支持 Range 分片请求，可流式播放）
curl "http://192.168.1.25:8100/api/v1/proxy/file?path=%E6%8A%96%E9%9F%B3%2Fxxx.mp4&token=<TOKEN>" \
  -H "Range: bytes=0-1023" \
  -o video_part.mp4
```

成功响应：
- 封面：`200 OK`，`Content-Type: image/jpeg`
- 视频：`200 OK`，`Content-Type: video/mp4`，支持 `Range` 分片请求（返回 `206 Partial Content`）

### 7.2 前端使用示例

```javascript
const base = "http://192.168.1.25:8100";
const token = "your_token";

// 封面图
const coverUrl = `${base}/api/v1/proxy/file?path=${encodeURIComponent(cover)}&token=${token}`;
// <img src="${coverUrl}" />

// 视频播放（HTML5 自动支持 Range 流式播放）
const videoUrl = `${base}/api/v1/proxy/file?path=${encodeURIComponent(video_play_addr)}&token=${token}`;
// <video src="${videoUrl}" controls></video>
```

---

## 覆盖需求对照

| 你的需求 | 对应接口 |
|---|---|
| 1 登录 | `POST /api/v1/auth/login`（见第 1 节） |
| 2 随机视频（分页/分类/模糊/时间） | `GET /api/v1/registry/videos/random`（见第 2 节）；非随机列表 `GET /api/v1/registry/records` |
| 3 收藏文件夹接口 | `GET/POST/DELETE /api/v1/favorite-folders`（见第 4 节） |
| 4 指定文件夹内收藏视频 | `GET /api/v1/favorite-folders/{folder_id}/items`（见第 5 节） |
| 5 我的喜欢 | `GET /api/v1/like-items`（见第 6 节） |
| 6 视频/封面安全访问 | `GET /api/v1/proxy/file`（见第 7 节） |