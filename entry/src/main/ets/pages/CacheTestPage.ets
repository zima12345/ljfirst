/*
 * 缓存系统测试页面
 * 提供完整的缓存功能测试界面
 */
import router from '@ohos.router';
import { promptAction } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { 
  CacheManager, 
  CacheManagerConfig, 
  CacheItemInput, 
  CacheResult, 
  CacheStatistics,
  DEFAULT_CACHE_CONFIG
} from '../lib/CacheManager';
import { EncryptionType } from '../lib/CacheEncryptionService';
import { 
  CacheStrategyType, 
  CacheStrategyConfig,
  DEFAULT_LRU_CONFIG,
  DEFAULT_FIFO_CONFIG
} from '../lib/CacheStrategy';

// 测试数据项接口
interface TestDataItem {
  key: string;
  data: Record<string, ESObject> | ESObject[] | string;
  type: string;
}

@Entry
@Component
struct CacheTestPage {
  @State private cacheManager: CacheManager = CacheManager.getInstance();
  @State private isInitialized: boolean = false;
  @State private logs: string[] = [];
  @State private statistics: CacheStatistics | null = null;
  
  // 缓存操作表单
  @State private cacheKey: string = '';
  @State private cacheValue: string = '';
  @State private cacheType: string = 'json';
  @State private cacheTTL: string = '';
  @State private getKey: string = '';
  @State private deleteKey: string = '';
  
  // 配置选项
  @State private encryptionType: EncryptionType = EncryptionType.AES;
  @State private strategyType: CacheStrategyType = CacheStrategyType.LRU;
  @State private maxSize: number = 50;
  @State private enableEncryption: boolean = true;
  @State private autoCleanup: boolean = true;
  
  // 测试数据
  @State private testJsonData: Record<string, ESObject> = {
    'name': 'Test User',
    'age': 25,
    'city': 'Beijing',
    'preferences': {
      'theme': 'dark',
      'language': 'zh-CN'
    }
  };
  
  @State private testArrayData: string[] = [
    '1', '4', '4', '0', '249','2','74','171','34'
  ];

  aboutToAppear(): void {
    this.addLog('缓存测试页面已加载');
    this.loadStatistics();
  }

  build() {
    Column() {
      // 头部导航
      Row() {
        Button('← 返回')
          .onClick(() => {
            router.back();
          })
          .backgroundColor('#4CAF50')
          .fontColor(Color.White)
          .borderRadius(8)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        
        Blank()
        
        Text('缓存系统测试')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
      }
      .width('100%')
      .padding(16)
      .backgroundColor('#f5f5f5')

      Scroll() {
        Column() {
          // 初始化部分
          this.buildInitSection()
          
          // 配置部分
          this.buildConfigSection()
          
          // 缓存操作部分
          this.buildCacheOperationSection()
          
          // 统计信息部分
          this.buildStatisticsSection()
          
          // 测试数据部分
          this.buildTestDataSection()
          
          // 日志部分
          this.buildLogSection()
        }
        .padding(16)
      }
      .layoutWeight(1)
    }
    .height('100%')
    .backgroundColor('#ffffff')
  }

  @Builder
  buildInitSection() {
    Column() {
      Text('🚀 缓存管理器初始化')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 12 })
      
      Row() {
        Text(this.isInitialized ? '✅ 已初始化' : '⏳ 未初始化')
          .fontSize(14)
          .fontColor(this.isInitialized ? '#4CAF50' : '#FF9800')
          .margin({ right: 12 })
        
        Blank()
        
        Button(this.isInitialized ? '重新初始化' : '初始化')
          .onClick(() => {
            this.initializeCacheManager();
          })
          .backgroundColor(this.isInitialized ? '#FF9800' : '#4CAF50')
          .fontColor(Color.White)
          .borderRadius(8)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
      }
      .width('100%')
      .margin({ bottom: 16 })
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#f8f9fa')
    .borderRadius(12)
    .margin({ bottom: 16 })
  }

  @Builder
  buildConfigSection() {
    Column() {
      Text('⚙️ 缓存配置')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 12 })
      
      // 加密设置
      Row() {
        Text('加密类型:')
          .fontSize(14)
          .width(80)
        
        Select([
          { value: 'AES' },
          { value: 'RSA' }
        ])
        .selected(this.encryptionType === EncryptionType.AES ? 0 : 1)
        .value(this.encryptionType === EncryptionType.AES ? 'AES' : 'RSA')
        .onSelect((index: number) => {
          this.encryptionType = index === 0 ? EncryptionType.AES : EncryptionType.RSA;
        })
        .layoutWeight(1)
      }
      .width('100%')
      .margin({ bottom: 12 })
      
      // 策略设置
      Row() {
        Text('缓存策略:')
          .fontSize(14)
          .width(80)
        
        Select([
          { value: 'LRU' },
          { value: 'FIFO' }
        ])
        .selected(this.strategyType === CacheStrategyType.LRU ? 0 : 1)
        .value(this.strategyType === CacheStrategyType.LRU ? 'LRU' : 'FIFO')
        .onSelect((index: number) => {
          this.strategyType = index === 0 ? CacheStrategyType.LRU : CacheStrategyType.FIFO;
        })
        .layoutWeight(1)
      }
      .width('100%')
      .margin({ bottom: 12 })
      
      // 最大缓存数量
      Row() {
        Text('最大缓存数:')
          .fontSize(14)
          .width(80)
        
        TextInput({ placeholder: '50', text: this.maxSize.toString() })
          .type(InputType.Number)
          .onChange((value: string) => {
            this.maxSize = parseInt(value) || 50;
          })
          .layoutWeight(1)
      }
      .width('100%')
      .margin({ bottom: 12 })
      
      // 开关选项
      Row() {
        Toggle({ type: ToggleType.Switch, isOn: this.enableEncryption })
          .selectedColor('#4CAF50')
          .onChange((isOn: boolean) => {
            this.enableEncryption = isOn;
          })
        
        Text('启用加密')
          .fontSize(14)
          .margin({ left: 8 })
        
        Blank()
        
        Toggle({ type: ToggleType.Switch, isOn: this.autoCleanup })
          .selectedColor('#4CAF50')
          .onChange((isOn: boolean) => {
            this.autoCleanup = isOn;
          })
        
        Text('自动清理')
          .fontSize(14)
          .margin({ left: 8 })
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#f8f9fa')
    .borderRadius(12)
    .margin({ bottom: 16 })
  }

  @Builder
  buildCacheOperationSection() {
    Column() {
      Text('📦 缓存操作')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 12 })
      
      // 设置缓存
      Column() {
        Text('设置缓存')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .margin({ bottom: 8 })
        
        TextInput({ placeholder: '缓存键', text: this.cacheKey })
          .onChange((value: string) => {
            this.cacheKey = value;
          })
          .margin({ bottom: 8 })
        
        TextArea({ placeholder: '缓存值（JSON/数组/字符串）', text: this.cacheValue })
          .height(80)
          .onChange((value: string) => {
            this.cacheValue = value;
          })
          .margin({ bottom: 8 })
        
        Row() {
          Text('数据类型:')
            .fontSize(14)
            .width(80)
          
          Select([
            { value: 'json' },
            { value: 'array' },
            { value: 'string' }
          ])
          .selected(this.cacheType === 'json' ? 0 : this.cacheType === 'array' ? 1 : 2)
          .value(this.cacheType === 'json' ? 'JSON对象' : this.cacheType === 'array' ? '数组' : '字符串')
          .onSelect((index: number) => {
            this.cacheType = index === 0 ? 'json' : index === 1 ? 'array' : 'string';
          })
          .layoutWeight(1)
        }
        .margin({ bottom: 8 })
        
        TextInput({ placeholder: '过期时间（毫秒，可选）', text: this.cacheTTL })
          .type(InputType.Number)
          .onChange((value: string) => {
            this.cacheTTL = value;
          })
          .margin({ bottom: 8 })
        
        Button('设置缓存')
          .onClick(() => {
            this.setCacheItem();
          })
          .backgroundColor('#4CAF50')
          .fontColor(Color.White)
          .width('100%')
      }
      .padding(12)
      .backgroundColor(Color.White)
      .borderRadius(8)
      .margin({ bottom: 12 })
      
      // 获取缓存
      Column() {
        Text('获取缓存')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .margin({ bottom: 8 })
        
        TextInput({ placeholder: '缓存键', text: this.getKey })
          .onChange((value: string) => {
            this.getKey = value;
          })
          .margin({ bottom: 8 })
        
        Button('获取缓存')
          .onClick(() => {
            this.getCacheItem();
          })
          .backgroundColor('#2196F3')
          .fontColor(Color.White)
          .width('100%')
      }
      .padding(12)
      .backgroundColor(Color.White)
      .borderRadius(8)
      .margin({ bottom: 12 })
      
      // 删除缓存
      Column() {
        Text('删除缓存')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .margin({ bottom: 8 })
        
        TextInput({ placeholder: '缓存键', text: this.deleteKey })
          .onChange((value: string) => {
            this.deleteKey = value;
          })
          .margin({ bottom: 8 })
        
        Row() {
          Button('删除缓存')
            .onClick(() => {
              this.deleteCacheItem();
            })
            .backgroundColor('#FF5722')
            .fontColor(Color.White)
            .layoutWeight(1)
            .margin({ right: 8 })
          
          Button('清空所有')
            .onClick(() => {
              this.clearAllCache();
            })
            .backgroundColor('#F44336')
            .fontColor(Color.White)
            .layoutWeight(1)
        }
        .width('100%')
      }
      .padding(12)
      .backgroundColor(Color.White)
      .borderRadius(8)
      .margin({ bottom: 12 })
      
      // 其他操作
      Row() {
        Button('手动清理')
          .onClick(() => {
            this.cleanupCache();
          })
          .backgroundColor('#FF9800')
          .fontColor(Color.White)
          .layoutWeight(1)
          .margin({ right: 8 })
        
        Button('JSON缓存')
          .onClick(() => {
            this.getJsonCaches();
          })
          .backgroundColor('#9C27B0')
          .fontColor(Color.White)
          .layoutWeight(1)
          .margin({ right: 8 })
        
        Button('数组缓存')
          .onClick(() => {
            this.getArrayCaches();
          })
          .backgroundColor('#673AB7')
          .fontColor(Color.White)
          .layoutWeight(1)
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#f8f9fa')
    .borderRadius(12)
    .margin({ bottom: 16 })
  }

  @Builder
  buildStatisticsSection() {
    Column() {
      Row() {
        Text('📊 缓存统计')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
        
        Blank()
        
        Button('刷新')
          .onClick(() => {
            this.loadStatistics();
          })
          .backgroundColor('#607D8B')
          .fontColor(Color.White)
          .borderRadius(8)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      }
      .width('100%')
      .margin({ bottom: 12 })
      
      if (this.statistics) {
        Column() {
          Row() {
            Text('总缓存数:')
              .fontSize(14)
              .width(100)
            Text(this.statistics.totalItems.toString())
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor('#4CAF50')
          }
          .width('100%')
          .margin({ bottom: 8 })
          
          Row() {
            Text('缓存策略:')
              .fontSize(14)
              .width(100)
            Text(this.statistics.strategy)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor('#2196F3')
          }
          .width('100%')
          .margin({ bottom: 8 })
          
          Row() {
            Text('加密状态:')
              .fontSize(14)
              .width(100)
            Text(this.statistics.encryptionEnabled ? '✅ 已启用' : '❌ 未启用')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.statistics.encryptionEnabled ? '#4CAF50' : '#FF5722')
          }
          .width('100%')
          .margin({ bottom: 8 })
          
          if (Object.keys(this.statistics.itemsByType).length > 0) {
            Text('按类型分布:')
              .fontSize(14)
              .margin({ bottom: 4 })
            
            ForEach(Object.entries(this.statistics.itemsByType), (entry: [string, number]) => {
              Row() {
                Text('  ' + entry[0] + ':')
                  .fontSize(12)
                  .width(80)
                Text(entry[1].toString())
                  .fontSize(12)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FF9800')
              }
              .width('100%')
              .margin({ bottom: 4 })
            })
          }
        }
        .width('100%')
      } else {
        Text('暂无统计数据')
          .fontSize(14)
          .fontColor('#999999')
          .textAlign(TextAlign.Center)
          .width('100%')
          .height(60)
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#f8f9fa')
    .borderRadius(12)
    .margin({ bottom: 16 })
  }

  @Builder
  buildTestDataSection() {
    Column() {
      Text('🧪 测试数据')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 12 })
      
      Row() {
        Button('测试JSON')
          .onClick(() => {
            this.testJsonCache();
          })
          .backgroundColor('#4CAF50')
          .fontColor(Color.White)
          .layoutWeight(1)
          .margin({ right: 8 })
        
        Button('测试数组')
          .onClick(() => {
            this.testArrayCache();
          })
          .backgroundColor('#2196F3')
          .fontColor(Color.White)
          .layoutWeight(1)
          .margin({ right: 8 })
        
        Button('测试字符串')
          .onClick(() => {
            this.testStringCache();
          })
          .backgroundColor('#FF9800')
          .fontColor(Color.White)
          .layoutWeight(1)
      }
      .width('100%')
      .margin({ bottom: 12 })
      
      Button('批量测试')
        .onClick(() => {
          this.runBatchTest();
        })
        .backgroundColor('#9C27B0')
        .fontColor(Color.White)
        .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#f8f9fa')
    .borderRadius(12)
    .margin({ bottom: 16 })
  }

  @Builder
  buildLogSection() {
    Column() {
      Row() {
        Text('📋 操作日志')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
        
        Blank()
        
        Button('清空')
          .onClick(() => {
            this.logs = [];
          })
          .backgroundColor('#F44336')
          .fontColor(Color.White)
          .borderRadius(8)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      }
      .width('100%')
      .margin({ bottom: 12 })
      
      List() {
        ForEach(this.logs.slice(-20), (log: string, index: number) => {
          ListItem() {
            Text(log)
              .fontSize(12)
              .fontColor('#666666')
              .padding(8)
              .backgroundColor(index % 2 === 0 ? '#f5f5f5' : '#ffffff')
              .borderRadius(4)
              .width('100%')
          }
          .width('100%')
          .margin({ bottom: 4 })
        })
      }
      .height(200)
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#f8f9fa')
    .borderRadius(12)
  }

  /**
   * 初始化缓存管理器
   */
  private async initializeCacheManager(): Promise<void> {
    try {
      this.addLog('正在初始化缓存管理器...');
      
      const strategyConfig: CacheStrategyConfig = {
        type: this.strategyType,
        maxSize: this.maxSize,
        ttl: 24 * 60 * 60 * 1000, // 24小时
        cleanupInterval: 60 * 60 * 1000 // 1小时
      };
      
      const config: Partial<CacheManagerConfig> = {
        encryptionType: this.encryptionType,
        strategyConfig: strategyConfig,
        enableEncryption: this.enableEncryption,
        autoCleanup: this.autoCleanup
      };
      
      const result: boolean = await this.cacheManager.initialize(config);
      
      if (result) {
        this.isInitialized = true;
        this.addLog('✅ 缓存管理器初始化成功');
        this.loadStatistics();
        promptAction.showToast({ message: '缓存管理器初始化成功' });
      } else {
        this.addLog('❌ 缓存管理器初始化失败');
        promptAction.showToast({ message: '缓存管理器初始化失败' });
      }
    } catch (error) {
      this.addLog(`❌ 初始化异常: ${error}`);
      promptAction.showToast({ message: '初始化异常' });
    }
  }

  /**
   * 设置缓存项
   */
  private async setCacheItem(): Promise<void> {
    if (!this.isInitialized) {
      this.addLog('❌ 缓存管理器未初始化');
      return;
    }
    
    if (!this.cacheKey || !this.cacheValue) {
      this.addLog('❌ 缓存键和值不能为空');
      return;
    }
    
    try {
      let data: Record<string, ESObject> | ESObject[] | string;
      
      if (this.cacheType === 'json') {
        data = JSON.parse(this.cacheValue);
      } else if (this.cacheType === 'array') {
        data = JSON.parse(this.cacheValue);
      } else {
        data = this.cacheValue;
      }
      
      const input: CacheItemInput = {
        key: this.cacheKey,
        data: data,
        ttl: this.cacheTTL ? parseInt(this.cacheTTL) : undefined
      };
      
      const result: CacheResult<boolean> = await this.cacheManager.set(input);
      
      if (result.success) {
        this.addLog(`✅ 缓存设置成功: ${this.cacheKey} (加密: ${result.encrypted})`);
        this.loadStatistics();
        promptAction.showToast({ message: '缓存设置成功' });
      } else {
        this.addLog(`❌ 缓存设置失败: ${result.error}`);
        promptAction.showToast({ message: '缓存设置失败' });
      }
    } catch (error) {
      this.addLog(`❌ 设置缓存异常: ${error}`);
      promptAction.showToast({ message: '设置缓存异常' });
    }
  }

  /**
   * 获取缓存项
   */
  private async getCacheItem(): Promise<void> {
    if (!this.isInitialized) {
      this.addLog('❌ 缓存管理器未初始化');
      return;
    }
    
    if (!this.getKey) {
      this.addLog('❌ 缓存键不能为空');
      return;
    }
    
    try {
      const result: CacheResult<ESObject> = await this.cacheManager.get(this.getKey);
      
      if (result.success) {
        const dataStr: string = typeof result.data === 'string' ? result.data : JSON.stringify(result.data, null, 2);
        this.addLog(`✅ 获取缓存成功: ${this.getKey}\n数据: ${dataStr}`);
        promptAction.showToast({ message: '获取缓存成功' });
      } else {
        this.addLog(`❌ 获取缓存失败: ${result.error}`);
        promptAction.showToast({ message: '获取缓存失败' });
      }
    } catch (error) {
      this.addLog(`❌ 获取缓存异常: ${error}`);
      promptAction.showToast({ message: '获取缓存异常' });
    }
  }

  /**
   * 删除缓存项
   */
  private async deleteCacheItem(): Promise<void> {
    if (!this.isInitialized) {
      this.addLog('❌ 缓存管理器未初始化');
      return;
    }
    
    if (!this.deleteKey) {
      this.addLog('❌ 缓存键不能为空');
      return;
    }
    
    try {
      const result: CacheResult<boolean> = await this.cacheManager.delete(this.deleteKey);
      
      if (result.success) {
        this.addLog(`✅ 删除缓存成功: ${this.deleteKey}`);
        this.loadStatistics();
        promptAction.showToast({ message: '删除缓存成功' });
      } else {
        this.addLog(`❌ 删除缓存失败: ${result.error}`);
        promptAction.showToast({ message: '删除缓存失败' });
      }
    } catch (error) {
      this.addLog(`❌ 删除缓存异常: ${error}`);
      promptAction.showToast({ message: '删除缓存异常' });
    }
  }

  /**
   * 清空所有缓存
   */
  private async clearAllCache(): Promise<void> {
    if (!this.isInitialized) {
      this.addLog('❌ 缓存管理器未初始化');
      return;
    }
    
    try {
      const result: CacheResult<boolean> = await this.cacheManager.clear();
      
      if (result.success) {
        this.addLog('✅ 清空所有缓存成功');
        this.loadStatistics();
        promptAction.showToast({ message: '清空所有缓存成功' });
      } else {
        this.addLog(`❌ 清空缓存失败: ${result.error}`);
        promptAction.showToast({ message: '清空缓存失败' });
      }
    } catch (error) {
      this.addLog(`❌ 清空缓存异常: ${error}`);
      promptAction.showToast({ message: '清空缓存异常' });
    }
  }

  /**
   * 手动清理过期缓存
   */
  private async cleanupCache(): Promise<void> {
    if (!this.isInitialized) {
      this.addLog('❌ 缓存管理器未初始化');
      return;
    }
    
    try {
      const result: CacheResult<number> = await this.cacheManager.cleanup();
      
      if (result.success) {
        this.addLog(`✅ 清理过期缓存成功，清理了 ${result.data} 个项目`);
        this.loadStatistics();
        promptAction.showToast({ message: `清理了 ${result.data} 个过期项目` });
      } else {
        this.addLog(`❌ 清理过期缓存失败: ${result.error}`);
        promptAction.showToast({ message: '清理过期缓存失败' });
      }
    } catch (error) {
      this.addLog(`❌ 清理缓存异常: ${error}`);
      promptAction.showToast({ message: '清理缓存异常' });
    }
  }

  /**
   * 获取JSON类型缓存
   */
  private async getJsonCaches(): Promise<void> {
    if (!this.isInitialized) {
      this.addLog('❌ 缓存管理器未初始化');
      return;
    }
    
    try {
      const result: CacheResult<Record<string, ESObject>> = await this.cacheManager.getByType('json');
      
      if (result.success) {
        const count: number = Object.keys(result.data as ESObject).length;
        this.addLog(`✅ 获取JSON缓存成功，共 ${count} 个项目`);
        if (count > 0) {
          this.addLog(`数据: ${JSON.stringify(result.data, null, 2)}`);
        }
        promptAction.showToast({ message: `获取到 ${count} 个JSON缓存` });
      } else {
        this.addLog(`❌ 获取JSON缓存失败: ${result.error}`);
        promptAction.showToast({ message: '获取JSON缓存失败' });
      }
    } catch (error) {
      this.addLog(`❌ 获取JSON缓存异常: ${error}`);
      promptAction.showToast({ message: '获取JSON缓存异常' });
    }
  }

  /**
   * 获取数组类型缓存
   */
  private async getArrayCaches(): Promise<void> {
    if (!this.isInitialized) {
      this.addLog('❌ 缓存管理器未初始化');
      return;
    }
    
    try {
      const result: CacheResult<Record<string, ESObject>> = await this.cacheManager.getByType('array');
      
      if (result.success) {
        const count: number = Object.keys(result.data as ESObject).length;
        this.addLog(`✅ 获取数组缓存成功，共 ${count} 个项目`);
        if (count > 0) {
          this.addLog(`数据: ${JSON.stringify(result.data, null, 2)}`);
        }
        promptAction.showToast({ message: `获取到 ${count} 个数组缓存` });
      } else {
        this.addLog(`❌ 获取数组缓存失败: ${result.error}`);
        promptAction.showToast({ message: '获取数组缓存失败' });
      }
    } catch (error) {
      this.addLog(`❌ 获取数组缓存异常: ${error}`);
      promptAction.showToast({ message: '获取数组缓存异常' });
    }
  }

  /**
   * 测试JSON缓存
   */
  private async testJsonCache(): Promise<void> {
    if (!this.isInitialized) {
      this.addLog('❌ 缓存管理器未初始化');
      return;
    }
    
    try {
      const input: CacheItemInput = {
        key: 'test_json_' + Date.now(),
        data: this.testJsonData,
        ttl: 5 * 60 * 1000 // 5分钟
      };
      
      const result: CacheResult<boolean> = await this.cacheManager.set(input);
      
      if (result.success) {
        this.addLog(`✅ JSON测试缓存设置成功: ${input.key}`);
        this.loadStatistics();
        promptAction.showToast({ message: 'JSON测试缓存设置成功' });
      } else {
        this.addLog(`❌ JSON测试缓存设置失败: ${result.error}`);
        promptAction.showToast({ message: 'JSON测试缓存设置失败' });
      }
    } catch (error) {
      this.addLog(`❌ JSON测试缓存异常: ${error}`);
      promptAction.showToast({ message: 'JSON测试缓存异常' });
    }
  }

  /**
   * 测试数组缓存
   */
  private async testArrayCache(): Promise<void> {
    if (!this.isInitialized) {
      this.addLog('❌ 缓存管理器未初始化');
      return;
    }
    
    try {
      const input: CacheItemInput = {
        key: 'test_array_' + Date.now(),
        data: this.testArrayData,
        ttl: 5 * 60 * 1000 // 5分钟
      };
      
      const result: CacheResult<boolean> = await this.cacheManager.set(input);
      
      if (result.success) {
        this.addLog(`✅ 数组测试缓存设置成功: ${input.key}`);
        this.loadStatistics();
        promptAction.showToast({ message: '数组测试缓存设置成功' });
      } else {
        this.addLog(`❌ 数组测试缓存设置失败: ${result.error}`);
        promptAction.showToast({ message: '数组测试缓存设置失败' });
      }
    } catch (error) {
      this.addLog(`❌ 数组测试缓存异常: ${error}`);
      promptAction.showToast({ message: '数组测试缓存异常' });
    }
  }

  /**
   * 测试字符串缓存
   */
  private async testStringCache(): Promise<void> {
    if (!this.isInitialized) {
      this.addLog('❌ 缓存管理器未初始化');
      return;
    }
    
    try {
      const input: CacheItemInput = {
        key: 'test_string_' + Date.now(),
        data: 'This is a test string cache with encryption and LRU strategy.',
        ttl: 5 * 60 * 1000 // 5分钟
      };
      
      const result: CacheResult<boolean> = await this.cacheManager.set(input);
      
      if (result.success) {
        this.addLog(`✅ 字符串测试缓存设置成功: ${input.key}`);
        this.loadStatistics();
        promptAction.showToast({ message: '字符串测试缓存设置成功' });
      } else {
        this.addLog(`❌ 字符串测试缓存设置失败: ${result.error}`);
        promptAction.showToast({ message: '字符串测试缓存设置失败' });
      }
    } catch (error) {
      this.addLog(`❌ 字符串测试缓存异常: ${error}`);
      promptAction.showToast({ message: '字符串测试缓存异常' });
    }
  }

  /**
   * 批量测试
   */
  private async runBatchTest(): Promise<void> {
    if (!this.isInitialized) {
      this.addLog('❌ 缓存管理器未初始化');
      return;
    }
    
    this.addLog('🚀 开始批量测试...');
    
    try {
      // 测试多种数据类型
      const testData: TestDataItem[] = [
        { 
          key: 'batch_json_1', 
          data: { "type": 'json', "value": 'test1' } as Record<string, ESObject>,
          type: 'json' 
        },
        { 
          key: 'batch_array_1', 
          data: ['item1', 'item2', 'item3'] as ESObject[], 
          type: 'array' 
        },
        { 
          key: 'batch_string_1', 
          data: 'Simple string test' as string, 
          type: 'string' 
        },
        { 
          key: 'batch_json_2', 
          data: { "user": 'admin', "role": 'administrator' } as Record<string, ESObject>,
          type: 'json' 
        },
        { 
          key: 'batch_array_2', 
          data: [1, 2, 3, 4, 5] as ESObject[], 
          type: 'array' 
        }
      ];
      
      let successCount: number = 0;
      
      for (const item of testData) {
        const input: CacheItemInput = {
          key: item.key,
          data: item.data,
          ttl: 10 * 60 * 1000 // 10分钟
        };
        
        const result: CacheResult<boolean> = await this.cacheManager.set(input);
        if (result.success) {
          successCount++;
          this.addLog(`✅ 批量测试项目成功: ${item.key} (${item.type})`);
        } else {
          this.addLog(`❌ 批量测试项目失败: ${item.key} - ${result.error}`);
        }
      }
      
      this.addLog(`🎉 批量测试完成: ${successCount}/${testData.length} 成功`);
      this.loadStatistics();
      promptAction.showToast({ message: `批量测试完成: ${successCount}/${testData.length} 成功` });
      
    } catch (error) {
      this.addLog(`❌ 批量测试异常: ${error}`);
      promptAction.showToast({ message: '批量测试异常' });
    }
  }

  /**
   * 加载统计信息
   */
  private async loadStatistics(): Promise<void> {
    if (!this.isInitialized) {
      return;
    }
    
    try {
      const result: CacheResult<CacheStatistics> = await this.cacheManager.getStatistics();
      
      if (result.success) {
        this.statistics = result.data || null;
      } else {
        this.addLog(`❌ 获取统计信息失败: ${result.error}`);
      }
    } catch (error) {
      this.addLog(`❌ 获取统计信息异常: ${error}`);
    }
  }

  /**
   * 添加日志
   */
  private addLog(message: string): void {
    const timestamp: string = new Date().toLocaleTimeString();
    this.logs.push(`[${timestamp}] ${message}`);
  }
}

 