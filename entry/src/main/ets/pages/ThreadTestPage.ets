/*
 * 线程管理测试页面
 * 提供完整的线程功能测试界面
 */
import { ThreadManager } from '../lib/ThreadManager';
import { ThreadMonitor, ThreadHealth, AlertInfo } from '../lib/ThreadMonitor';
import { CommunicationScheduler, CommunicationTaskType } from '../lib/CommunicationScheduler';
import {
  ThreadMonitorData,
  PerformanceMetrics,
  TaskType,
  TaskPriority,
  ThreadTask,
  TaskResult,
  generateTaskId
} from '../lib/ThreadTypes';
import Logger from '../model/Logger';
import { promptAction } from '@kit.ArkUI';

const TAG: string = '[ThreadTestPage]';

interface TaskItem {
  id: string;
  type: string;
  priority: string;
  status: string;
  startTime: number;
  endTime?: number;
  success?: boolean;
  error?: string;
}

interface StatCard {
  title: string;
  value: string;
  unit: string;
  color: string;
}

@Entry
@Component
struct ThreadTestPage {
  // 线程管理器
  private threadManager: ThreadManager = ThreadManager.getInstance();
  private threadMonitor: ThreadMonitor = ThreadMonitor.getInstance();
  private communicationScheduler: CommunicationScheduler = CommunicationScheduler.getInstance();

  // 状态数据
  @State monitorData: ThreadMonitorData | null = null;
  @State performanceMetrics: PerformanceMetrics | null = null;
  @State threadHealth: ThreadHealth | null = null;
  @State activeAlerts: AlertInfo[] = [];
  @State taskHistory: TaskItem[] = [];
  
  // UI状态
  @State isInitialized: boolean = false;
  @State isMonitoring: boolean = false;
  @State selectedTab: number = 0;
  @State showAdvanced: boolean = false;
  
  // 任务配置
  @State taskUrl: string = 'https://httpbin.org/get';
  @State taskMethod: string = 'GET';
  @State taskPriority: TaskPriority = TaskPriority.NORMAL;
  @State taskCount: number = 1;
  @State autoRefresh: boolean = true;
  
  // 定时器
  private refreshTimer: number = -1;

  async aboutToAppear() {
    await this.initializeThreadManagement();
    this.setupAutoRefresh();
  }

  aboutToDisappear() {
    this.cleanup();
  }

  /**
   * 初始化线程管理
   */
  private async initializeThreadManagement(): Promise<void> {
    try {
      Logger.info(TAG, 'Initializing thread management...');
      
      // 初始化各个管理器
      await this.threadManager.initialize();
      await this.communicationScheduler.initialize();
      this.threadMonitor.start();
      
      // 更新初始数据
      await this.refreshData();
      
      this.isInitialized = true;
      this.isMonitoring = true;
      
      Logger.info(TAG, 'Thread management initialized successfully');
    } catch (error) {
      Logger.error(TAG, `Failed to initialize thread management: ${error}`);
      
      promptAction.showToast({
        message: '线程管理初始化失败',
        duration: 2000
      });
    }
  }

  /**
   * 设置自动刷新
   */
  private setupAutoRefresh(): void {
    if (this.refreshTimer !== -1) {
      clearInterval(this.refreshTimer);
    }
    
    this.refreshTimer = setInterval(async () => {
      if (this.autoRefresh && this.isInitialized) {
        await this.refreshData();
      }
    }, 2000);
  }

  /**
   * 刷新数据
   */
  private async refreshData(): Promise<void> {
    try {
      // 获取监控数据
      this.monitorData = this.threadMonitor.getCurrentData();
      this.performanceMetrics = this.threadMonitor.getCurrentMetrics();
      this.threadHealth = this.threadMonitor.getThreadHealth();
      this.activeAlerts = this.threadMonitor.getAlerts(true);
      
      Logger.debug(TAG, 'Data refreshed successfully');
    } catch (error) {
      Logger.error(TAG, `Failed to refresh data: ${error}`);
    }
  }

  /**
   * 清理资源
   */
  private cleanup(): void {
    if (this.refreshTimer !== -1) {
      clearInterval(this.refreshTimer);
      this.refreshTimer = -1;
    }
    
    this.threadMonitor.stop();
  }

  /**
   * 提交测试任务
   */
  private async submitTestTask(): Promise<void> {
    try {
      for (let i = 0; i < this.taskCount; i++) {
        const taskId: string = await this.communicationScheduler.submitHttpTask(
          CommunicationTaskType.HTTP_GET,
          {
            url: `${this.taskUrl}?test=${i}`,
            method: this.taskMethod,
            timeout: 10000
          },
          {
            priority: this.taskPriority
          }
        );

        // 添加到任务历史
        const taskItem: TaskItem = {
          id: taskId,
          type: 'HTTP',
          priority: this.taskPriority,
          status: 'Running',
          startTime: Date.now()
        };
        
        this.taskHistory = [taskItem, ...this.taskHistory.slice(0, 19)]; // 保留最近20个任务
      }
      
      promptAction.showToast({
        message: `已提交 ${this.taskCount} 个任务`,
        duration: 1500
      });
      
    } catch (error) {
      Logger.error(TAG, `Failed to submit task: ${error}`);
      
      promptAction.showToast({
        message: '任务提交失败',
        duration: 2000
      });
    }
  }

  /**
   * 提交计算任务
   */
  private async submitComputeTask(): Promise<void> {
    try {
      const task: ThreadTask = {
        id: generateTaskId(),
        type: TaskType.DATA_TRANSFORMATION,
        priority: this.taskPriority,
        payload: {
          data: Array.from<number, number>({ length: 1000 }, () => Math.random() * 100),
          operation: 'sort_and_filter'
        },
        timeout: 5000,
        createdAt: Date.now(),
        callback: (result: TaskResult) => {
          // 更新任务历史
          const taskIndex = this.taskHistory.findIndex(t => t.id === task.id);
          if (taskIndex > -1) {
            this.taskHistory[taskIndex].status = result.success ? 'Completed' : 'Failed';
            this.taskHistory[taskIndex].endTime = Date.now();
            this.taskHistory[taskIndex].success = result.success;
            this.taskHistory[taskIndex].error = result.error;
          }
        }
      };

      await this.threadManager.submitTask(task);
      
      // 添加到任务历史
      const taskItem: TaskItem = {
        id: task.id,
        type: 'Compute',
        priority: this.taskPriority,
        status: 'Running',
        startTime: Date.now()
      };
      
      this.taskHistory = [taskItem, ...this.taskHistory.slice(0, 19)];
      
      promptAction.showToast({
        message: '计算任务已提交',
        duration: 1500
      });
      
    } catch (error) {
      Logger.error(TAG, `Failed to submit compute task: ${error}`);
      
      promptAction.showToast({
        message: '计算任务提交失败',
        duration: 2000
      });
    }
  }

  /**
   * 清空任务历史
   */
  private clearTaskHistory(): void {
    this.taskHistory = [];
    
    promptAction.showToast({
      message: '任务历史已清空',
      duration: 1500
    });
  }

  /**
   * 解决告警
   */
  private resolveAlert(alertId: string): void {
    this.threadMonitor.resolveAlert(alertId);
    this.activeAlerts = this.threadMonitor.getAlerts(true);
    
    promptAction.showToast({
      message: '告警已解决',
      duration: 1500
    });
  }

  /**
   * 获取统计卡片数据
   */
  private getStatCards(): StatCard[] {
    if (!this.monitorData || !this.performanceMetrics) {
      return [];
    }

    return [
      {
        title: '总线程数',
        value: this.monitorData.totalWorkers.toString(),
        unit: '',
        color: '#007DFF'
      },
      {
        title: '活跃线程',
        value: this.monitorData.activeWorkers.toString(),
        unit: '',
        color: '#00C853'
      },
      {
        title: '已完成任务',
        value: this.monitorData.completedTasks.toString(),
        unit: '',
        color: '#FF6D00'
      },
      {
        title: '成功率',
        value: this.performanceMetrics.resourceUtilization ? 
          ((this.monitorData.completedTasks / (this.monitorData.completedTasks + this.monitorData.failedTasks || 1)) * 100).toFixed(1) : '0',
        unit: '%',
        color: '#9C27B0'
      },
      {
        title: '平均执行时间',
        value: this.monitorData.averageExecutionTime.toFixed(0),
        unit: 'ms',
        color: '#795548'
      },
      {
        title: 'CPU使用率',
        value: this.performanceMetrics.resourceUtilization ? 
          this.performanceMetrics.resourceUtilization.cpu.toFixed(1) : '0',
        unit: '%',
        color: '#E91E63'
      }
    ];
  }

  /**
   * 获取健康状态颜色
   */
  private getHealthColor(): string {
    if (!this.threadHealth) return '#CCCCCC';
    
    switch (this.threadHealth.overall) {
      case 'healthy':
        return '#4CAF50';
      case 'warning':
        return '#FF9800';
      case 'critical':
        return '#F44336';
      default:
        return '#CCCCCC';
    }
  }

  /**
   * 获取任务状态颜色
   */
  private getTaskStatusColor(status: string): string {
    switch (status) {
      case 'Running':
        return '#2196F3';
      case 'Completed':
        return '#4CAF50';
      case 'Failed':
        return '#F44336';
      default:
        return '#757575';
    }
  }

  build() {
    Column() {
      // 标题栏
      Row() {
        Text('线程管理测试')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
        
        Blank()
        
        // 自动刷新开关
        Row() {
          Text('自动刷新')
            .fontSize(14)
            .fontColor('#666666')
          
          Toggle({ type: ToggleType.Switch, isOn: this.autoRefresh })
            .size({ width: 40, height: 20 })
            .onChange((isOn: boolean) => {
              this.autoRefresh = isOn;
              if (isOn) {
                this.setupAutoRefresh();
              } else if (this.refreshTimer !== -1) {
                clearInterval(this.refreshTimer);
                this.refreshTimer = -1;
              }
            })
        }
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .height(50)
      .padding({ left: 20, right: 20 })
      .justifyContent(FlexAlign.SpaceBetween)

      if (!this.isInitialized) {
        // 加载状态
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .color('#007DFF')
          
          Text('正在初始化线程管理...')
            .fontSize(16)
            .fontColor('#666666')
            .margin({ top: 10 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        // 主内容
        Tabs({ index: this.selectedTab, controller: new TabsController() }) {
          // 监控面板
          TabContent() {
            this.buildMonitorPanel()
          }
          .tabBar('监控面板')

          // 任务测试
          TabContent() {
            this.buildTaskTestPanel()
          }
          .tabBar('任务测试')

          // 性能分析
          TabContent() {
            this.buildPerformancePanel()
          }
          .tabBar('性能分析')

          // 告警中心
          TabContent() {
            this.buildAlertPanel()
          }
          .tabBar('告警中心')
        }
        .width('100%')
        .height('calc(100% - 50px)')
        .backgroundColor('#F5F5F5')
        .onChange((index: number) => {
          this.selectedTab = index;
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }

  /**
   * 构建监控面板
   */
  @Builder
  buildMonitorPanel() {
    Column() {
      // 统计卡片
      Grid() {
        ForEach(this.getStatCards(), (card: StatCard, index: number) => {
          GridItem() {
            Column() {
              Text(card.value + card.unit)
                .fontSize(24)
                .fontWeight(FontWeight.Bold)
                .fontColor(card.color)
              
              Text(card.title)
                .fontSize(12)
                .fontColor('#666666')
                .margin({ top: 4 })
            }
            .width('100%')
            .height(80)
            .backgroundColor('#FFFFFF')
            .borderRadius(8)
            .justifyContent(FlexAlign.Center)
            .shadow({ radius: 2, color: 'rgba(0,0,0,0.1)', offsetY: 1 })
          }
        })
      }
      .columnsTemplate('1fr 1fr 1fr')
      .rowsTemplate('1fr 1fr')
      .columnsGap(10)
      .rowsGap(10)
      .width('100%')
      .height(180)
      .margin({ top: 10, bottom: 20 })

      // 健康状态
      Column() {
        Row() {
          Text('系统健康状态')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#333333')
          
          Blank()
          
          Row() {
            Circle({ width: 12, height: 12 })
              .fill(this.getHealthColor())
            
            Text(this.threadHealth?.overall || 'unknown')
              .fontSize(14)
              .fontColor(this.getHealthColor())
              .margin({ left: 6 })
          }
        }
        .width('100%')
        .margin({ bottom: 10 })

        if (this.threadHealth && this.threadHealth.score) {
          Progress({
            value: this.threadHealth.score,
            total: 100,
            type: ProgressType.Linear
          })
            .width('100%')
            .height(6)
            .color(this.getHealthColor())
            .backgroundColor('#E0E0E0')
        }

        if (this.threadHealth && this.threadHealth.issues.length > 0) {
          Column() {
            ForEach(this.threadHealth.issues, (issue: string) => {
              Text(`• ${issue}`)
                .fontSize(12)
                .fontColor('#F44336')
                .width('100%')
                .margin({ top: 4 })
            })
          }
          .margin({ top: 10 })
        }
      }
      .width('100%')
      .backgroundColor('#FFFFFF')
      .borderRadius(8)
      .padding(16)
      .shadow({ radius: 2, color: 'rgba(0,0,0,0.1)', offsetY: 1 })

      Blank()
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 16 })
  }

  /**
   * 构建任务测试面板
   */
  @Builder
  buildTaskTestPanel() {
    Column() {
      // 任务配置
      Column() {
        Text('任务配置')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#333333')
          .alignSelf(ItemAlign.Start)
          .margin({ bottom: 16 })

        // URL输入
        Column() {
          Text('请求URL')
            .fontSize(14)
            .fontColor('#666666')
            .alignSelf(ItemAlign.Start)
            .margin({ bottom: 6 })
          
          TextInput({ text: this.taskUrl })
            .width('100%')
            .height(40)
            .borderRadius(6)
            .backgroundColor('#F8F8F8')
            .onChange((value: string) => {
              this.taskUrl = value;
            })
        }
        .margin({ bottom: 12 })

        // 方法和优先级
        Row() {
          Column() {
            Text('请求方法')
              .fontSize(14)
              .fontColor('#666666')
              .alignSelf(ItemAlign.Start)
              .margin({ bottom: 6 })
            
            Select([
              { value: 'GET' },
              { value: 'POST' },
              { value: 'PUT' },
              { value: 'DELETE' }
            ])
              .selected(0)
              .value(this.taskMethod)
              .font({ size: 14 })
              .onSelect((index: number, value: string) => {
                this.taskMethod = value;
              })
              .width('100%')
              .height(40)
          }
          .layoutWeight(1)

          Column() {
            Text('优先级')
              .fontSize(14)
              .fontColor('#666666')
              .alignSelf(ItemAlign.Start)
              .margin({ bottom: 6 })
            
            Select([
              { value: 'LOW' },
              { value: 'NORMAL' },
              { value: 'HIGH' },
              { value: 'URGENT' }
            ])
              .selected(1)
              .value(this.taskPriority)
              .font({ size: 14 })
              .onSelect((index: number, value: string) => {
                this.taskPriority = value as TaskPriority;
              })
              .width('100%')
              .height(40)
          }
          .layoutWeight(1)
          .margin({ left: 12 })
        }
        .margin({ bottom: 12 })

        // 任务数量
        Column() {
          Text(`任务数量: ${this.taskCount}`)
            .fontSize(14)
            .fontColor('#666666')
            .alignSelf(ItemAlign.Start)
            .margin({ bottom: 6 })
          
          Slider({
            value: this.taskCount,
            min: 1,
            max: 10,
            step: 1,
            style: SliderStyle.OutSet
          })
            .width('100%')
            .trackColor('#E0E0E0')
            .selectedColor('#007DFF')
            .onChange((value: number) => {
              this.taskCount = Math.round(value);
            })
        }
        .margin({ bottom: 20 })

        // 操作按钮
        Row() {
          Button('提交HTTP任务')
            .type(ButtonType.Normal)
            .backgroundColor('#007DFF')
            .fontColor('#FFFFFF')
            .borderRadius(6)
            .layoutWeight(1)
            .onClick(() => {
              this.submitTestTask();
            })

          Button('提交计算任务')
            .type(ButtonType.Normal)
            .backgroundColor('#00C853')
            .fontColor('#FFFFFF')
            .borderRadius(6)
            .layoutWeight(1)
            .margin({ left: 12 })
            .onClick(() => {
              this.submitComputeTask();
            })
        }
        .width('100%')
      }
      .width('100%')
      .backgroundColor('#FFFFFF')
      .borderRadius(8)
      .padding(16)
      .shadow({ radius: 2, color: 'rgba(0,0,0,0.1)', offsetY: 1 })
      .margin({ bottom: 16 })

      // 任务历史
      Column() {
        Row() {
          Text('任务历史')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#333333')
          
          Blank()
          
          Button('清空')
            .type(ButtonType.Normal)
            .backgroundColor('#F44336')
            .fontColor('#FFFFFF')
            .borderRadius(4)
            .height(28)
            .fontSize(12)
            .onClick(() => {
              this.clearTaskHistory();
            })
        }
        .width('100%')
        .margin({ bottom: 12 })

        if (this.taskHistory.length === 0) {
          Text('暂无任务历史')
            .fontSize(14)
            .fontColor('#999999')
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 20 })
        } else {
          List() {
            ForEach(this.taskHistory, (task: TaskItem) => {
              ListItem() {
                Row() {
                  Column() {
                    Text(task.id)
                      .fontSize(12)
                      .fontColor('#333333')
                      .fontWeight(FontWeight.Medium)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    
                    Text(`${task.type} | ${task.priority}`)
                      .fontSize(10)
                      .fontColor('#666666')
                      .margin({ top: 2 })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  Column() {
                    Text(task.status)
                      .fontSize(12)
                      .fontColor(this.getTaskStatusColor(task.status))
                      .fontWeight(FontWeight.Medium)
                    
                    if (task.endTime) {
                      Text(`${task.endTime - task.startTime}ms`)
                        .fontSize(10)
                        .fontColor('#666666')
                        .margin({ top: 2 })
                    }
                  }
                  .alignItems(HorizontalAlign.End)
                }
                .width('100%')
                .padding({ top: 8, bottom: 8, left: 12, right: 12 })
                .backgroundColor(task.status === 'Failed' ? '#FFEBEE' : '#FFFFFF')
                .borderRadius(6)
                .margin({ bottom: 4 })
              }
            })
          }
          .width('100%')
          .height(300)
          .scrollBar(BarState.Auto)
        }
      }
      .width('100%')
      .backgroundColor('#FFFFFF')
      .borderRadius(8)
      .padding(16)
      .shadow({ radius: 2, color: 'rgba(0,0,0,0.1)', offsetY: 1 })

      Blank()
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 16 })
  }

  /**
   * 构建性能分析面板
   */
  @Builder
  buildPerformancePanel() {
    Column() {
      Text('性能分析功能开发中...')
        .fontSize(16)
        .fontColor('#666666')
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ top: 50 })
      
      Blank()
    }
    .width('100%')
    .height('100%')
    .padding(16)
  }

  /**
   * 构建告警面板
   */
  @Builder
  buildAlertPanel() {
    Column() {
      if (this.activeAlerts.length === 0) {
        Column() {
          Image('/common/images/ic_check_circle.png')
            .width(60)
            .height(60)
            .opacity(0.6)
          
          Text('暂无活跃告警')
            .fontSize(16)
            .fontColor('#666666')
            .margin({ top: 16 })
          
          Text('系统运行正常')
            .fontSize(14)
            .fontColor('#999999')
            .margin({ top: 8 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        List() {
          ForEach(this.activeAlerts, (alert: AlertInfo) => {
            ListItem() {
              Column() {
                Row() {
                  Text(alert.type)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#F44336')
                  
                  Blank()
                  
                  Text(new Date(alert.timestamp).toLocaleTimeString())
                    .fontSize(12)
                    .fontColor('#666666')
                }
                .width('100%')
                .margin({ bottom: 8 })

                Text(alert.message)
                  .fontSize(12)
                  .fontColor('#333333')
                  .width('100%')
                  .margin({ bottom: 12 })

                Button('解决')
                  .type(ButtonType.Normal)
                  .backgroundColor('#007DFF')
                  .fontColor('#FFFFFF')
                  .borderRadius(4)
                  .height(28)
                  .fontSize(12)
                  .alignSelf(ItemAlign.End)
                  .onClick(() => {
                    this.resolveAlert(alert.id);
                  })
              }
              .width('100%')
              .backgroundColor('#FFFFFF')
              .borderRadius(8)
              .padding(16)
              .margin({ bottom: 8 })
              .shadow({ radius: 2, color: 'rgba(0,0,0,0.1)', offsetY: 1 })
            }
          })
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .height('100%')
    .padding(16)
  }
} 