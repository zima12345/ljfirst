/*
 * HTTP工具类使用示例页面
 */
import { httpUtil, HttpResponse } from '../lib/HTTPmodule';
import { IdModel, InfoModel, UploadModel } from '../types/types';
import { writeFile, readFile } from '../common/fileFs';
import fs from '@ohos.file.fs';
import router from '@ohos.router';

// 错误信息接口
interface ErrorInfo {
  error: string;
}

// 配置信息接口
interface ConfigInfo {
  baseURL?: string;
  message?: string;
  'Custom-Header'?: string;
  'API-Version'?: string;
}

@Entry
@Component
struct HttpUtilDemo {
  scroller: Scroller = new Scroller();
  @State requestStatus: string = '';
  @State requestResult: string = '';
  @State uploadProgress: number = 0;
  @State downloadProgress: number = 0;
  @State isLoading: boolean = false;

  // 请求URL配置
  // private baseUrl: string = 'https://whyta.cn';
  // private getUrl: string = '/api/yiyan?key=36de5db81215';
  // private postUrl: string = '/tpc/post';
  // private putUrl: string = '/tpc/put';
  // private deleteUrl: string = '/tpc/delete';
  // private uploadUrl: string = '/tpc/upload';
  // private downloadUrl: string = '/tpc/download/blue.jpg';
  private baseUrl: string = 'http://192.168.168.254/action/login';
  private getUrl: string = '/shelltool?get=oducfg;';
  private postUrl: string = '/login';
  private putUrl: string = '/tpc/put';
  private deleteUrl: string = '/tpc/delete';
  private uploadUrl: string = '/tpc/upload';
  private downloadUrl: string = '/tpc/download/blue.jpg';

  @Styles
  ButtonStyle() {
    .width(120)
    .height(40)
    .margin({ bottom: 10, right: 10 })
  }

  @Styles
  SectionStyle() {
    .width('100%')
    .padding(16)
    .margin({ bottom: 16 })
    .backgroundColor('#f5f5f5')
    .borderRadius(8)
  }

  build() {
    Scroll(this.scroller) {
      Column() {
        // 返回按钮
        Row() {
          Button('返回')
            .width(80)
            .height(35)
            .fontSize(14)
            .backgroundColor('#FF6B6B')
            .onClick(() => {
              router.back();
            })
          Blank()
        }
        .width('100%')
        .margin({ bottom: 16 })

        // 标题
        Text('HTTP工具类使用示例')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .margin({ bottom: 20 })

        // 基础请求示例
        Column() {
          Text('基础请求示例')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .margin({ bottom: 10 })

          Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Start }) {
            Button('GET请求').ButtonStyle().onClick(() => {
              this.performGetRequest();
            })

            Button('POST请求').ButtonStyle().onClick(() => {
              this.performPostRequest();
            })

            Button('PUT请求').ButtonStyle().onClick(() => {
              this.performPutRequest();
            })

            Button('DELETE请求').ButtonStyle().onClick(() => {
              this.performDeleteRequest();
            })
          }
        }.SectionStyle()

        // 文件操作示例
        Column() {
          Text('文件操作示例')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .margin({ bottom: 10 })

          Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Start }) {
            Button('文件上传').ButtonStyle().onClick(() => {
              this.performUpload();
            })

            Button('文件下载').ButtonStyle().onClick(() => {
              this.performDownload();
            })
          }

          // 上传进度
          if (this.uploadProgress > 0) {
            Column() {
              Text(`上传进度: ${this.uploadProgress}%`)
                .fontSize(14)
                .margin({ top: 8 })
              Progress({ value: this.uploadProgress, type: ProgressType.Linear })
                .color('#007DFF')
                .width('100%')
                .margin({ top: 4 })
            }
          }

          // 下载进度
          if (this.downloadProgress > 0) {
            Column() {
              Text(`下载进度: ${this.downloadProgress}%`)
                .fontSize(14)
                .margin({ top: 8 })
              Progress({ value: this.downloadProgress, type: ProgressType.Linear })
                .color('#36D')
                .width('100%')
                .margin({ top: 4 })
            }
          }
        }.SectionStyle()

        // 工具配置示例
        Column() {
          Text('工具配置示例')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .margin({ bottom: 10 })

          Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Start }) {
            Button('设置BaseURL').ButtonStyle().onClick(() => {
              this.setBaseURL();
            })

            Button('设置请求头').ButtonStyle().onClick(() => {
              this.setHeaders();
            })

            Button('重置配置').ButtonStyle().onClick(() => {
              this.resetConfig();
            })
          }
        }.SectionStyle()

        // 加载状态
        if (this.isLoading) {
          Row() {
            LoadingProgress()
              .color('#007DFF')
              .width(40)
              .height(40)
            Text('请求中...')
              .fontSize(16)
              .margin({ left: 10 })
          }
          .justifyContent(FlexAlign.Center)
          .margin({ top: 20, bottom: 20 })
        }

        // 请求状态
        if (this.requestStatus) {
          Column() {
            Text('请求状态')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .margin({ bottom: 10 })

            Text(this.requestStatus)
              .fontSize(14)
              .fontColor(this.requestStatus.includes('成功') ? '#00AA00' : '#FF4444')
              .padding(12)
              .backgroundColor('#f0f0f0')
              .borderRadius(6)
              .width('100%')
          }.SectionStyle()
        }

        // 请求结果
        if (this.requestResult) {
          Column() {
            Text('请求结果')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .margin({ bottom: 10 })

            Text(this.requestResult)
              .fontSize(12)
              .fontFamily('monospace')
              .padding(12)
              .backgroundColor('#f8f8f8')
              .borderRadius(6)
              .width('100%')
              .maxLines(20)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }.SectionStyle()
        }

        // 清空结果按钮
        Button('清空结果')
          .width(120)
          .height(40)
          .margin({ top: 20 })
          .onClick(() => {
            this.clearResults();
          })
      }
      .padding(16)
    }
    .scrollable(ScrollDirection.Vertical)
    .scrollBar(BarState.Auto)
  }

  /**
   * 执行GET请求
   */
  private async performGetRequest(): Promise<void> {
    this.setLoading(true, 'GET请求中...');
    
    try {
      const response: HttpResponse<InfoModel[]> = await httpUtil.get<InfoModel[]>(this.getUrl);
      
      this.requestStatus = `GET请求成功: ${response.code}`;
      this.requestResult = JSON.stringify(response, null, 2);
    } catch (error) {
      this.requestStatus = `GET请求失败: ${(error as Error).message}`;
      const errorInfo: ErrorInfo = { error: (error as Error).message };
      this.requestResult = JSON.stringify(errorInfo, null, 2);
    } finally {
      this.setLoading(false);
    }
  }

  /**
   * 执行POST请求
   */
  private async performPostRequest(): Promise<void> {
    this.setLoading(true, 'POST请求中...');
    
    try {
      const postData: IdModel = { id: 123 };
      const response: HttpResponse<InfoModel> = await httpUtil.post<InfoModel>(this.postUrl, postData);
      
      this.requestStatus = `POST请求成功: ${response.code}`;
      this.requestResult = JSON.stringify(response, null, 2);
    } catch (error) {
      this.requestStatus = `POST请求失败: ${(error as Error).message}`;
      const errorInfo: ErrorInfo = { error: (error as Error).message };
      this.requestResult = JSON.stringify(errorInfo, null, 2);
    } finally {
      this.setLoading(false);
    }
  }

  /**
   * 执行PUT请求
   */
  private async performPutRequest(): Promise<void> {
    this.setLoading(true, 'PUT请求中...');
    
    try {
      const putData: IdModel = { id: 456 };
      const response: HttpResponse<string> = await httpUtil.put<string>(this.putUrl, putData);
      
      this.requestStatus = `PUT请求成功: ${response.code}`;
      this.requestResult = JSON.stringify(response, null, 2);
    } catch (error) {
      this.requestStatus = `PUT请求失败: ${(error as Error).message}`;
      const errorInfo: ErrorInfo = { error: (error as Error).message };
      this.requestResult = JSON.stringify(errorInfo, null, 2);
    } finally {
      this.setLoading(false);
    }
  }

  /**
   * 执行DELETE请求
   */
  private async performDeleteRequest(): Promise<void> {
    this.setLoading(true, 'DELETE请求中...');
    
    try {
      const response: HttpResponse<string> = await httpUtil.delete<string>(this.deleteUrl);
      
      this.requestStatus = `DELETE请求成功: ${response.code}`;
      this.requestResult = JSON.stringify(response, null, 2);
    } catch (error) {
      this.requestStatus = `DELETE请求失败: ${(error as Error).message}`;
      const errorInfo: ErrorInfo = { error: (error as Error).message };
      this.requestResult = JSON.stringify(errorInfo, null, 2);
    } finally {
      this.setLoading(false);
    }
  }

  /**
   * 执行文件上传
   */
  private async performUpload(): Promise<void> {
    this.setLoading(true, '文件上传中...');
    this.uploadProgress = 0;
    
    try {
      // 创建测试文件
      const context: Context = getContext(this);
      const testContent = "这是一个测试上传文件的内容";
      const cacheDir: string = context.cacheDir;
      const fileName = 'test-upload.txt';
      
      // 写入测试文件
      writeFile(cacheDir, fileName, testContent);
      
      // 读取文件内容
      const buffer: ArrayBuffer = readFile(`${cacheDir}/${fileName}`);
      
      const response: HttpResponse<UploadModel> = await httpUtil.upload<UploadModel>(
        this.uploadUrl,
        buffer,
        {
          filename: fileName,
          type: 'text/plain',
          context: context,
          onProgress: (progress: number) => {
            this.uploadProgress = progress;
          }
        }
      );
      
      this.requestStatus = `文件上传成功: ${response.code}`;
      this.requestResult = JSON.stringify(response, null, 2);
    } catch (error) {
      this.requestStatus = `文件上传失败: ${(error as Error).message}`;
      const errorInfo: ErrorInfo = { error: (error as Error).message };
      this.requestResult = JSON.stringify(errorInfo, null, 2);
    } finally {
      this.setLoading(false);
    }
  }

  /**
   * 执行文件下载
   */
  private async performDownload(): Promise<void> {
    this.setLoading(true, '文件下载中...');
    this.downloadProgress = 0;
    
    try {
      const context: Context = getContext(this);
      const filePath = `${context.cacheDir}/downloaded-blue.jpg`;
      
      // 如果文件已存在，先删除
      try {
        fs.accessSync(filePath);
        fs.unlinkSync(filePath);
      } catch (err) {
        // 文件不存在，忽略错误
      }
      
      const response: HttpResponse<string> = await httpUtil.download(
        this.downloadUrl,
        filePath,
        {
          context: context,
          onProgress: (progress: number) => {
            this.downloadProgress = progress;
          }
        }
      );
      
      this.requestStatus = `文件下载成功: ${response.code}`;
      this.requestResult = JSON.stringify(response, null, 2);
    } catch (error) {
      this.requestStatus = `文件下载失败: ${(error as Error).message}`;
      const errorInfo: ErrorInfo = { error: (error as Error).message };
      this.requestResult = JSON.stringify(errorInfo, null, 2);
    } finally {
      this.setLoading(false);
    }
  }

  /**
   * 设置BaseURL
   */
  private setBaseURL(): void {
    const newBaseURL = 'https://api.example.com';
    httpUtil.setBaseURL(newBaseURL);
    
    this.requestStatus = `BaseURL已设置为: ${newBaseURL}`;
    const configInfo: ConfigInfo = { baseURL: newBaseURL };
    this.requestResult = JSON.stringify(configInfo, null, 2);
  }

  /**
   * 设置请求头
   */
  private setHeaders(): void {
    httpUtil.setHeader('Custom-Header', 'CustomValue');
    httpUtil.setHeader('API-Version', 'v1.0');
    
    this.requestStatus = '自定义请求头已设置';
    const configInfo: ConfigInfo = {
      'Custom-Header': 'CustomValue',
      'API-Version': 'v1.0'
    };
    this.requestResult = JSON.stringify(configInfo, null, 2);
  }

  /**
   * 重置配置
   */
  private resetConfig(): void {
    httpUtil.setBaseURL(this.baseUrl);
    httpUtil.setHeader('Custom-Header', '');
    httpUtil.setHeader('API-Version', '');
    
    this.requestStatus = '配置已重置为默认值';
    const configInfo: ConfigInfo = { 
      baseURL: this.baseUrl,
      message: '已重置为默认配置'
    };
    this.requestResult = JSON.stringify(configInfo, null, 2);
  }

  /**
   * 设置加载状态
   */
  private setLoading(loading: boolean, status?: string): void {
    this.isLoading = loading;
    if (status) {
      this.requestStatus = status;
    }
  }

  /**
   * 清空结果
   */
  private clearResults(): void {
    this.requestStatus = '';
    this.requestResult = '';
    this.uploadProgress = 0;
    this.downloadProgress = 0;
    this.isLoading = false;
  }
} 